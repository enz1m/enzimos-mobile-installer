/* mfcdec: hardware video decoder for Samsung's MFC on Google Tensor,
 * through its downstream V4L2 driver ("MFC", the s5p-mfc-dec node). That driver is a stateful
 * decoder with its own rules: both queues take V4L2_MEMORY_DMABUF only (no MMAP), the capture
 * format can only be read once the firmware has parsed the stream's header (G_FMT waits for it),
 * dynamic DPB mode must be switched on, and per-buffer flags (the empty input that ends a stream)
 * go in through a vendor control set before the QBUF. Buffers come from the DMA-BUF heaps
 * (/dev/dma_heap, readable by everyone).
 *
 * In WebKit's web process, where its sink takes DMA-BUFs (its GPU process composites), the
 * decoder's own capture buffers go out as they are (NV12 in one buffer, uncached); each goes back
 * to the decoder once the last reference to its memory is gone. Elsewhere the pictures are copied
 * out as NV12. */
#ifdef HAVE_CONFIG_H
#include "config.h"
#endif
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <string.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <linux/videodev2.h>
#include <linux/dma-buf.h>
#include <linux/dma-heap.h>
#include <gst/gst.h>
#include <gst/video/video.h>
#include <gst/video/gstvideodecoder.h>
#include <gst/allocators/allocators.h>

GST_DEBUG_CATEGORY_STATIC (mfc_debug);
#define GST_CAT_DEFAULT mfc_debug

/* the driver's vendor ABI (include/uapi of the gs kernels: mfc_media.h) */
#define MFC_CID_BASE (V4L2_CTRL_CLASS_MPEG | 0x2000)
#define MFC_CID_SRC_BUF_FLAG (MFC_CID_BASE + 30)
#define MFC_CID_DYNAMIC_DPB_MODE (MFC_CID_BASE + 95)
#define MFC_FLAG_EMPTY_DATA (1u << 30)
#define MFC_PIX_FMT_NV12N v4l2_fourcc ('N', 'N', '1', '2')     /* NV12, both planes in one buffer */
#define N_IN 8
#define MAX_OUT 32

typedef struct { int fd; guint8 *p; gsize len; } HeapMem;

typedef struct _GstMfcDec {
  GstVideoDecoder parent;
  gchar *device;
  int heap, heap_uncached;
  int fd;                       /* -1: no session */
  gboolean capturing;           /* the capture queue is set up (after the header) */
  guint32 fourcc;
  gint width, height;           /* display size from caps */
  gint pic_w, pic_h;            /* what the firmware reports */
  gint stride, y_size;
  HeapMem in[N_IN];
  gboolean in_free[N_IN];
  HeapMem out[MAX_OUT];
  guint nout;
  GstVideoCodecState *out_state;
  /* zero copy (see the header comment): released capture buffers, by (gen << 8 | index) */
  gboolean dmabuf;
  GstAllocator *dmabuf_alloc;
  guint gen;
  GMutex rel_lock;
  GArray *released;
  gboolean eos_seen;
  /* pictures go out as soon as the firmware has them: a thread waits on the device */
  GThread *out_thread;
  volatile gint out_running;
} GstMfcDec;
typedef struct _GstMfcDecClass { GstVideoDecoderClass parent_class; } GstMfcDecClass;

G_DEFINE_TYPE (GstMfcDec, gst_mfc_dec, GST_TYPE_VIDEO_DECODER);
#define SELF(o) ((GstMfcDec *) (o))

static GstStaticPadTemplate sink_tmpl = GST_STATIC_PAD_TEMPLATE ("sink", GST_PAD_SINK, GST_PAD_ALWAYS,
    GST_STATIC_CAPS ("video/x-h264, stream-format=(string)byte-stream, alignment=(string)au, "
        "profile=(string){ constrained-baseline, baseline, main, high }, "
        "width=(int)[16,4096], height=(int)[16,4096]; "
        "video/x-h265, stream-format=(string)byte-stream, alignment=(string)au, profile=(string)main, "
        "width=(int)[16,4096], height=(int)[16,4096]; "
        "video/x-vp9, profile=(string)0, width=(int)[16,4096], height=(int)[16,4096]; "
        "video/x-vp8, width=(int)[16,4096], height=(int)[16,4096]"));
static GstStaticPadTemplate src_tmpl = GST_STATIC_PAD_TEMPLATE ("src", GST_PAD_SRC, GST_PAD_ALWAYS,
    GST_STATIC_CAPS ("video/x-raw(memory:DMABuf), format = (string) DMA_DRM, drm-format = (string) NV12; "
        GST_VIDEO_CAPS_MAKE ("NV12")));

static GstCaps *
dmabuf_caps (void)
{
  return gst_caps_from_string ("video/x-raw(memory:DMABuf), format = (string) DMA_DRM, drm-format = (string) NV12");
}

/* The decoder's node: the V4L2 device named s5p-mfc-dec */
static gchar *
find_device (void)
{
  GDir *d = g_dir_open ("/sys/class/video4linux", 0, NULL);
  const gchar *e;
  gchar *found = NULL;
  if (!d)
    return NULL;
  while (!found && (e = g_dir_read_name (d))) {
    gchar *path = g_strdup_printf ("/sys/class/video4linux/%s/name", e), *name = NULL;
    if (g_file_get_contents (path, &name, NULL, NULL) && g_str_equal (g_strstrip (name), "s5p-mfc-dec"))
      found = g_strdup_printf ("/dev/%s", e);
    g_free (name);
    g_free (path);
  }
  g_dir_close (d);
  return found;
}

static gboolean
heap_alloc (int heap, gsize len, HeapMem * m)
{
  struct dma_heap_allocation_data a = { 0 };
  a.len = (len + 4095) & ~(gsize) 4095;
  a.fd_flags = O_RDWR | O_CLOEXEC;
  if (ioctl (heap, DMA_HEAP_IOCTL_ALLOC, &a) < 0)
    return FALSE;
  m->fd = a.fd;
  m->len = a.len;
  m->p = mmap (NULL, m->len, PROT_READ | PROT_WRITE, MAP_SHARED, m->fd, 0);
  if (m->p == MAP_FAILED) {
    close (m->fd);
    m->fd = -1;
    return FALSE;
  }
  return TRUE;
}

static void
heap_free (HeapMem * m)
{
  if (m->fd >= 0) {
    munmap (m->p, m->len);
    close (m->fd);
  }
  m->fd = -1;
}

static void
session_close (GstMfcDec * self)
{
  guint i;
  if (self->fd >= 0) {
    int t = V4L2_BUF_TYPE_VIDEO_OUTPUT_MPLANE;
    ioctl (self->fd, VIDIOC_STREAMOFF, &t);
    t = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
    ioctl (self->fd, VIDIOC_STREAMOFF, &t);
    close (self->fd);
    self->fd = -1;
  }
  for (i = 0; i < N_IN; i++)
    heap_free (&self->in[i]);
  for (i = 0; i < MAX_OUT; i++)
    heap_free (&self->out[i]);
  self->nout = 0;
  self->capturing = FALSE;
  g_mutex_lock (&self->rel_lock);
  self->gen++;
  g_mutex_unlock (&self->rel_lock);
}

/* A picture handed out as a DMA-BUF: its memory is gone, the capture buffer can be filled again */
typedef struct
{
  GstMfcDec *self;
  guint index, gen;
} Release;

static void
released (gpointer data, GstMiniObject * obj)
{
  Release *r = data;
  guint v = (r->gen << 8) | r->index;
  (void) obj;
  g_mutex_lock (&r->self->rel_lock);
  if (r->self->released)
    g_array_append_val (r->self->released, v);
  g_mutex_unlock (&r->self->rel_lock);
  gst_object_unref (r->self);
  g_free (r);
}

static gboolean
cap_queue (GstMfcDec * self, guint i)
{
  struct v4l2_plane pl[1] = { {0} };
  struct v4l2_buffer b = { 0 };
  b.index = i;
  b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
  b.memory = V4L2_MEMORY_DMABUF;
  b.length = 1;
  b.m.planes = pl;
  pl[0].m.fd = self->out[i].fd;
  pl[0].length = self->out[i].len;
  if (ioctl (self->fd, VIDIOC_QBUF, &b) < 0) {
    GST_WARNING_OBJECT (self, "capture QBUF %u: %s", i, g_strerror (errno));
    return FALSE;
  }
  return TRUE;
}

/* After the header: the picture format, the capture buffers, streaming. G_FMT waits for the
 * firmware's parse of what was queued. */
static gboolean
cap_setup (GstMfcDec * self)
{
  struct v4l2_format fc = { 0 };
  struct v4l2_requestbuffers rb = { 0 };
  struct v4l2_control mc = { V4L2_CID_MIN_BUFFERS_FOR_CAPTURE, 0 };
  int t = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
  guint i;

  fc.type = t;
  if (ioctl (self->fd, VIDIOC_G_FMT, &fc) < 0) {
    GST_WARNING_OBJECT (self, "no stream header parsed: %s", g_strerror (errno));
    return FALSE;
  }
  fc.fmt.pix_mp.pixelformat = MFC_PIX_FMT_NV12N;
  fc.fmt.pix_mp.num_planes = 1;
  if (ioctl (self->fd, VIDIOC_S_FMT, &fc) < 0 || ioctl (self->fd, VIDIOC_G_FMT, &fc) < 0
      || fc.fmt.pix_mp.pixelformat != MFC_PIX_FMT_NV12N) {
    GST_ERROR_OBJECT (self, "NV12 output refused: %s", g_strerror (errno));
    return FALSE;
  }
  self->pic_w = fc.fmt.pix_mp.width;
  self->pic_h = fc.fmt.pix_mp.height;
  self->stride = fc.fmt.pix_mp.plane_fmt[0].bytesperline;
  /* (one buffer: the luma plane over the 16-aligned height, the chroma right after it) */
  self->y_size = self->stride * GST_ROUND_UP_16 (self->pic_h);
  ioctl (self->fd, VIDIOC_G_CTRL, &mc);
  /* (a few more when downstream holds pictures: WebKit and its compositor keep two or three) */
  rb.count = MIN (MAX (mc.value, 4) + (self->dmabuf ? 8 : 4), MAX_OUT);
  rb.type = t;
  rb.memory = V4L2_MEMORY_DMABUF;
  if (ioctl (self->fd, VIDIOC_REQBUFS, &rb) < 0) {
    GST_ERROR_OBJECT (self, "capture REQBUFS %u: %s", rb.count, g_strerror (errno));
    return FALSE;
  }
  self->nout = MIN (rb.count, MAX_OUT);
  g_mutex_lock (&self->rel_lock);
  self->gen++;
  if (self->released)
    g_array_set_size (self->released, 0);
  g_mutex_unlock (&self->rel_lock);
  for (i = 0; i < self->nout; i++)
    /* (uncached as DMA-BUFs for the GPU, else every import cleans the caches; cached to copy out) */
    if (!heap_alloc (self->dmabuf && self->heap_uncached >= 0 ? self->heap_uncached : self->heap,
            MAX (fc.fmt.pix_mp.plane_fmt[0].sizeimage, (guint) self->y_size * 3 / 2), &self->out[i]))
      return FALSE;
  for (i = 0; i < self->nout; i++)
    if (!cap_queue (self, i))
      return FALSE;
  if (ioctl (self->fd, VIDIOC_STREAMON, &t) < 0)
    return FALSE;
  self->capturing = TRUE;
  GST_INFO_OBJECT (self, "pictures %dx%d: stride %d, %u buffers (the stream needs %d)",
      self->pic_w, self->pic_h, self->stride, self->nout, mc.value);
  return TRUE;
}

static gboolean
session_open (GstMfcDec * self)
{
  struct v4l2_format fo = { 0 };
  struct v4l2_requestbuffers rb = { 0 };
  struct v4l2_control dpb = { MFC_CID_DYNAMIC_DPB_MODE, 1 };
  guint i;
  int t;

  self->fd = open (self->device, O_RDWR | O_NONBLOCK | O_CLOEXEC);
  if (self->fd < 0) {
    GST_ERROR_OBJECT (self, "open %s: %s", self->device, g_strerror (errno));
    return FALSE;
  }
  fo.type = V4L2_BUF_TYPE_VIDEO_OUTPUT_MPLANE;
  fo.fmt.pix_mp.width = self->width;
  fo.fmt.pix_mp.height = self->height;
  fo.fmt.pix_mp.pixelformat = self->fourcc;
  fo.fmt.pix_mp.num_planes = 1;
  /* (a coded picture is at most about half the raw one; larger ones get a larger buffer) */
  fo.fmt.pix_mp.plane_fmt[0].sizeimage = MAX (1 << 20, self->width * self->height * 3 / 4);
  if (ioctl (self->fd, VIDIOC_S_FMT, &fo) < 0)
    goto fail;
  ioctl (self->fd, VIDIOC_S_CTRL, &dpb);
  rb.count = N_IN;
  rb.type = V4L2_BUF_TYPE_VIDEO_OUTPUT_MPLANE;
  rb.memory = V4L2_MEMORY_DMABUF;
  if (ioctl (self->fd, VIDIOC_REQBUFS, &rb) < 0 || rb.count < N_IN)
    goto fail;
  for (i = 0; i < N_IN; i++) {
    if (!heap_alloc (self->heap, fo.fmt.pix_mp.plane_fmt[0].sizeimage, &self->in[i]))
      goto fail;
    self->in_free[i] = TRUE;
  }
  t = V4L2_BUF_TYPE_VIDEO_OUTPUT_MPLANE;
  if (ioctl (self->fd, VIDIOC_STREAMON, &t) < 0)
    goto fail;
  self->eos_seen = FALSE;
  self->capturing = FALSE;
  return TRUE;
fail:
  GST_ERROR_OBJECT (self, "session setup failed: %s", g_strerror (errno));
  session_close (self);
  return FALSE;
}

static gboolean
queue_input (GstMfcDec * self, guint i, GstVideoCodecFrame * frame)
{
  struct v4l2_plane pl[1] = { {0} };
  struct v4l2_buffer b = { 0 };
  struct dma_buf_sync s = { 0 };
  GstMapInfo map;
  b.index = i;
  b.type = V4L2_BUF_TYPE_VIDEO_OUTPUT_MPLANE;
  b.memory = V4L2_MEMORY_DMABUF;
  b.length = 1;
  b.m.planes = pl;
  if (frame) {
    if (!frame->input_buffer || !gst_buffer_map (frame->input_buffer, &map, GST_MAP_READ))
      return FALSE;
    if (map.size > self->in[i].len) {
      HeapMem m;
      if (!heap_alloc (self->heap, map.size + (map.size >> 2), &m)) {
        gst_buffer_unmap (frame->input_buffer, &map);
        return FALSE;
      }
      heap_free (&self->in[i]);
      self->in[i] = m;
    }
    s.flags = DMA_BUF_SYNC_START | DMA_BUF_SYNC_WRITE;
    ioctl (self->in[i].fd, DMA_BUF_IOCTL_SYNC, &s);
    memcpy (self->in[i].p, map.data, map.size);
    s.flags = DMA_BUF_SYNC_END | DMA_BUF_SYNC_WRITE;
    ioctl (self->in[i].fd, DMA_BUF_IOCTL_SYNC, &s);
    pl[0].bytesused = map.size;
    gst_buffer_unmap (frame->input_buffer, &map);
    /* the frame number travels in the timestamp and comes back on the picture */
    b.timestamp.tv_sec = frame->system_frame_number / 1000000;
    b.timestamp.tv_usec = frame->system_frame_number % 1000000;
  } else {
    /* the end of the stream: an empty input flagged so (the flag goes with the next QBUF) */
    struct v4l2_control c = { MFC_CID_SRC_BUF_FLAG, MFC_FLAG_EMPTY_DATA };
    ioctl (self->fd, VIDIOC_S_CTRL, &c);
    pl[0].bytesused = 0;
  }
  pl[0].m.fd = self->in[i].fd;
  pl[0].length = self->in[i].len;
  if (ioctl (self->fd, VIDIOC_QBUF, &b) < 0) {
    GST_WARNING_OBJECT (self, "input QBUF: %s", g_strerror (errno));
    return FALSE;
  }
  GST_LOG_OBJECT (self, "input %u: %u bytes, frame %u", i, pl[0].bytesused, frame ? frame->system_frame_number : 0);
  self->in_free[i] = FALSE;
  return TRUE;
}

/* The capture buffers downstream let go of go back to the decoder */
static void
requeue_released (GstMfcDec * self)
{
  guint k;
  g_mutex_lock (&self->rel_lock);
  if (self->released && self->fd >= 0 && self->capturing)
    for (k = 0; k < self->released->len; k++) {
      guint v = g_array_index (self->released, guint, k);
      if ((v >> 8) == (self->gen & 0xffffff) && (v & 0xff) < self->nout)
        cap_queue (self, v & 0xff);
    }
  if (self->released)
    g_array_set_size (self->released, 0);
  g_mutex_unlock (&self->rel_lock);
}

/* A picture as the decoder's DMA-BUF (no copy); *held: the capture buffer is downstream's now */
static GstFlowReturn
push_dmabuf (GstMfcDec * self, GstVideoCodecFrame * frame, guint i, gboolean * held)
{
  GstVideoDecoder *dec = GST_VIDEO_DECODER (self);
  GstBuffer *buf = gst_buffer_new ();
  int fd = dup (self->out[i].fd);
  GstMemory *mem;
  gsize offset[GST_VIDEO_MAX_PLANES] = { 0, (gsize) self->y_size };
  gint stride[GST_VIDEO_MAX_PLANES] = { self->stride, self->stride };
  Release *r;

  if (fd < 0) {
    gst_buffer_unref (buf);
    gst_video_decoder_drop_frame (dec, frame);
    return GST_FLOW_ERROR;
  }
  mem = gst_dmabuf_allocator_alloc (self->dmabuf_alloc, fd, self->out[i].len);
  r = g_new (Release, 1);
  r->self = gst_object_ref (self);
  r->index = i;
  r->gen = self->gen & 0xffffff;
  /* (the memory, not the buffer: copies of the buffer share it) */
  gst_mini_object_weak_ref (GST_MINI_OBJECT (mem), released, r);
  gst_buffer_append_memory (buf, mem);
  gst_buffer_add_video_meta_full (buf, GST_VIDEO_FRAME_FLAG_NONE, GST_VIDEO_FORMAT_NV12,
      GST_VIDEO_INFO_WIDTH (&self->out_state->info), GST_VIDEO_INFO_HEIGHT (&self->out_state->info), 2, offset, stride);
  frame->output_buffer = buf;
  *held = TRUE;
  return gst_video_decoder_finish_frame (dec, frame);
}

/* The frame a picture is: pictures come out in display order, so the waiting frame shown first
 * (the driver's copy of the input's timestamp is not reliable: with B-frames some pictures carry
 * another frame's); without timestamps, the frame whose number came back */
static GstVideoCodecFrame *
picture_frame (GstMfcDec * self, guint32 sfn)
{
  GstVideoDecoder *dec = GST_VIDEO_DECODER (self);
  GList *frames = gst_video_decoder_get_frames (dec), *l;
  GstVideoCodecFrame *best = NULL;
  for (l = frames; l; l = l->next) {
    GstVideoCodecFrame *f = l->data;
    if (GST_CLOCK_TIME_IS_VALID (f->pts) && (!best || f->pts < best->pts))
      best = f;
  }
  if (best)
    gst_video_codec_frame_ref (best);
  g_list_free_full (frames, (GDestroyNotify) gst_video_codec_frame_unref);
  return best ? best : gst_video_decoder_get_frame (dec, sfn);
}

static GstFlowReturn
push_picture (GstMfcDec * self, guint i, guint32 sfn, gboolean * held)
{
  GstVideoDecoder *dec = GST_VIDEO_DECODER (self);
  GstVideoCodecFrame *frame = picture_frame (self, sfn);
  GstFlowReturn ret;
  GstVideoFrame vf;
  struct dma_buf_sync s = { 0 };
  const guint8 *y, *uv;
  gint row, w, h;

  if (!frame) {                 /* already pushed before a session restart */
    GST_DEBUG_OBJECT (self, "no frame %u", sfn);
    return GST_FLOW_OK;
  }
  if (self->dmabuf)
    return push_dmabuf (self, frame, i, held);
  ret = gst_video_decoder_allocate_output_frame (dec, frame);
  if (ret != GST_FLOW_OK) {
    gst_video_decoder_drop_frame (dec, frame);
    return ret;
  }
  if (!gst_video_frame_map (&vf, &self->out_state->info, frame->output_buffer, GST_MAP_WRITE)) {
    gst_video_decoder_drop_frame (dec, frame);
    return GST_FLOW_ERROR;
  }
  s.flags = DMA_BUF_SYNC_START | DMA_BUF_SYNC_READ;
  ioctl (self->out[i].fd, DMA_BUF_IOCTL_SYNC, &s);
  w = MIN (GST_VIDEO_FRAME_WIDTH (&vf), self->stride);
  h = MIN (GST_VIDEO_FRAME_HEIGHT (&vf), self->pic_h);
  y = self->out[i].p;
  uv = y + self->y_size;
  for (row = 0; row < h; row++)
    memcpy ((guint8 *) GST_VIDEO_FRAME_PLANE_DATA (&vf, 0) + row * GST_VIDEO_FRAME_PLANE_STRIDE (&vf, 0),
        y + (gsize) row * self->stride, w);
  for (row = 0; row < (h + 1) / 2; row++)
    memcpy ((guint8 *) GST_VIDEO_FRAME_PLANE_DATA (&vf, 1) + row * GST_VIDEO_FRAME_PLANE_STRIDE (&vf, 1),
        uv + (gsize) row * self->stride, w);
  s.flags = DMA_BUF_SYNC_END | DMA_BUF_SYNC_READ;
  ioctl (self->out[i].fd, DMA_BUF_IOCTL_SYNC, &s);
  gst_video_frame_unmap (&vf);
  return gst_video_decoder_finish_frame (dec, frame);
}

/* Dequeue whatever is ready; wait up to timeout_ms for something. Returns FALSE on a fatal error. */
static gboolean
service (GstMfcDec * self, int timeout_ms, GstFlowReturn * flow)
{
  struct pollfd pf = { self->fd, POLLIN | POLLOUT, 0 };
  struct v4l2_plane pl[1];
  struct v4l2_buffer b;

  requeue_released (self);
  /* (what poll reports is only the wait: both queues are tried whatever it says) */
  if (poll (&pf, 1, timeout_ms) < 0)
    return TRUE;
  for (;;) {
    memset (&b, 0, sizeof b);
    b.type = V4L2_BUF_TYPE_VIDEO_OUTPUT_MPLANE;
    b.memory = V4L2_MEMORY_DMABUF;
    b.length = 1;
    b.m.planes = pl;
    if (ioctl (self->fd, VIDIOC_DQBUF, &b) < 0)
      break;
    GST_LOG_OBJECT (self, "input %u back", b.index);
    if (b.index < N_IN)
      self->in_free[b.index] = TRUE;
  }
  if (self->capturing) {
    for (;;) {
      gboolean held = FALSE;
      memset (&b, 0, sizeof b);
      memset (pl, 0, sizeof pl);
      b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
      b.memory = V4L2_MEMORY_DMABUF;
      b.length = 1;
      b.m.planes = pl;
      if (ioctl (self->fd, VIDIOC_DQBUF, &b) < 0)
        break;
      GST_LOG_OBJECT (self, "picture %u: %u bytes, frame %u, flags %#x", b.index, pl[0].bytesused,
          (guint32) (b.timestamp.tv_sec * 1000000 + b.timestamp.tv_usec), b.flags);
      if (pl[0].bytesused == 0) {
        self->eos_seen = TRUE;  /* (the empty picture after the last one) */
      } else if (*flow == GST_FLOW_OK) {
        *flow = push_picture (self, b.index, (guint32) (b.timestamp.tv_sec * 1000000 + b.timestamp.tv_usec), &held);
      }
      /* (one handed out comes back when downstream lets go of it) */
      if (!held && !cap_queue (self, b.index))
        return FALSE;
    }
  }
  if (pf.revents & POLLERR)
    return !self->capturing;    /* (before the header, POLLERR only says nothing is streaming yet) */
  return TRUE;
}

static gint
free_input (GstMfcDec * self)
{
  guint i;
  for (i = 0; i < N_IN; i++)
    if (self->in_free[i])
      return i;
  return -1;
}

static gboolean
submit (GstMfcDec * self, GstVideoCodecFrame * frame, GstFlowReturn * flow)
{
  gint i, tries = 0;
  while ((i = free_input (self)) < 0) {
    if (!service (self, 100, flow) || ++tries > 50)
      return FALSE;
    if (self->fd < 0)
      return FALSE;
  }
  if (!queue_input (self, i, frame))
    return FALSE;
  /* the first input carries the header: the capture side can be set up once it is parsed */
  if (frame && !self->capturing && !cap_setup (self))
    return FALSE;
  return TRUE;
}

static gboolean
drain (GstMfcDec * self)
{
  GstFlowReturn flow = GST_FLOW_OK;
  gint waited = 0;
  if (self->fd < 0)
    return TRUE;
  if (self->capturing) {
    if (!submit (self, NULL, &flow))
      return FALSE;
    while (!self->eos_seen && waited < 2000 && self->fd >= 0) {
      if (!service (self, 50, &flow))
        return FALSE;
      waited += 50;
    }
  }
  /* the session is finished after an end of stream: the next frame opens a new one */
  session_close (self);
  return TRUE;
}

/* The output thread: waits for decoded pictures and hands them on. The session is only touched
 * under the stream lock, and only if it is still the one waited on. */
static gpointer
out_loop (gpointer data)
{
  GstMfcDec *self = data;
  GstVideoDecoder *dec = GST_VIDEO_DECODER (self);
  while (g_atomic_int_get (&self->out_running)) {
    int fd = g_atomic_int_get (&self->fd);
    struct pollfd pf;
    if (fd < 0 || !self->capturing) {
      g_usleep (5000);
      continue;
    }
    /* (pictures downstream let go of go back first: without them the decoder may have none to fill) */
    if (self->dmabuf && g_rec_mutex_trylock (&dec->stream_lock)) {
      if (self->fd == fd)
        requeue_released (self);
      g_rec_mutex_unlock (&dec->stream_lock);
    }
    pf.fd = fd;
    pf.events = POLLIN;
    pf.revents = 0;
    if (poll (&pf, 1, 20) <= 0 || (pf.revents & POLLNVAL))
      continue;
    /* (only tried: stop() may hold the stream lock while it waits for this thread to end) */
    if (!g_rec_mutex_trylock (&dec->stream_lock)) {
      g_usleep (2000);
      continue;
    }
    if (self->fd == fd) {
      GstFlowReturn flow = GST_FLOW_OK;
      if (!service (self, 0, &flow)) {
        session_close (self);
        g_rec_mutex_unlock (&dec->stream_lock);
        GST_ELEMENT_ERROR (self, STREAM, DECODE, ("hardware decoding failed"), (NULL));
        continue;
      }
    }
    g_rec_mutex_unlock (&dec->stream_lock);
  }
  return NULL;
}

static GstFlowReturn
gst_mfc_dec_handle_frame (GstVideoDecoder * dec, GstVideoCodecFrame * frame)
{
  GstMfcDec *self = SELF (dec);
  GstFlowReturn flow = GST_FLOW_OK;

  if (self->fd < 0 && !session_open (self))
    goto error;
  if (!submit (self, frame, &flow))
    goto error;
  gst_video_codec_frame_unref (frame);
  if (!service (self, 0, &flow))
    goto error;
  return flow;
error:
  gst_video_codec_frame_unref (frame);
  session_close (self);
  GST_ELEMENT_ERROR (self, STREAM, DECODE, ("hardware decoding failed"), (NULL));
  return GST_FLOW_ERROR;
}

static gboolean
gst_mfc_dec_set_format (GstVideoDecoder * dec, GstVideoCodecState * state)
{
  GstMfcDec *self = SELF (dec);
  GstStructure *s = gst_caps_get_structure (state->caps, 0);
  const gchar *n = gst_structure_get_name (s);
  GstVideoCodecState *out;
  guint32 fourcc;
  gint w = 0, h = 0;

  if (g_str_equal (n, "video/x-h264"))
    fourcc = V4L2_PIX_FMT_H264;
  else if (g_str_equal (n, "video/x-h265"))
    fourcc = V4L2_PIX_FMT_HEVC;
  else if (g_str_equal (n, "video/x-vp9"))
    fourcc = V4L2_PIX_FMT_VP9;
  else if (g_str_equal (n, "video/x-vp8"))
    fourcc = V4L2_PIX_FMT_VP8;
  else
    return FALSE;
  /* 8-bit 4:2:0 output only: no 10-bit / 4:4:4 profiles. The pad template names the profiles, so
   * a stream that says it is 10-bit goes to a software decoder; a profile told only here (demuxers
   * may leave it out of the caps) is refused here too */
  if (gst_structure_has_field (s, "profile")) {
    const gchar *pr = gst_structure_get_string (s, "profile");
    if (pr && ((fourcc == V4L2_PIX_FMT_VP9 && strcmp (pr, "0")) ||
            (fourcc == V4L2_PIX_FMT_HEVC && strcmp (pr, "main")))) {
      GST_WARNING_OBJECT (self, "unsupported profile %s", pr);
      return FALSE;
    }
  }
  gst_structure_get_int (s, "width", &w);
  gst_structure_get_int (s, "height", &h);
  if (w <= 0 || h <= 0)
    return FALSE;
  if (self->fd >= 0 && (fourcc != self->fourcc || w != self->width || h != self->height))
    drain (self);
  self->fourcc = fourcc;
  self->width = w;
  self->height = h;
  {
    /* zero copy where what follows takes DMA-BUFs (WebKit's sink, when its GPU process composites) */
    GstCaps *dc = dmabuf_caps ();
    GstCaps *peer = gst_pad_peer_query_caps (GST_VIDEO_DECODER_SRC_PAD (dec), dc);
    const gchar *env = g_getenv ("GST_MFC_FORMAT");
    self->dmabuf = peer && !gst_caps_is_empty (peer) && !(env && g_ascii_strcasecmp (env, "NV12") == 0);
    gst_caps_unref (dc);
    if (peer)
      gst_caps_unref (peer);
  }
  out = gst_video_decoder_set_output_state (dec, GST_VIDEO_FORMAT_NV12, w, h, state);
  if (self->dmabuf) {
    GstVideoInfoDmaDrm drm;
    gst_video_info_dma_drm_init (&drm);
    drm.vinfo = out->info;
    drm.drm_fourcc = gst_video_dma_drm_fourcc_from_format (GST_VIDEO_FORMAT_NV12);
    drm.drm_modifier = 0;       /* DRM_FORMAT_MOD_LINEAR */
    if (out->caps)
      gst_caps_unref (out->caps);
    out->caps = gst_video_info_dma_drm_to_caps (&drm);
  }
  GST_INFO_OBJECT (self, "output %s", self->dmabuf ? "DMA-BUF NV12 (no copy)" : "NV12");
  if (self->out_state)
    gst_video_codec_state_unref (self->out_state);
  self->out_state = out;        /* its info maps the output frames */
  return gst_video_decoder_negotiate (dec);
}

static GstFlowReturn
gst_mfc_dec_finish (GstVideoDecoder * dec)
{
  return drain (SELF (dec)) ? GST_FLOW_OK : GST_FLOW_ERROR;
}

static GstFlowReturn
gst_mfc_dec_drain (GstVideoDecoder * dec)
{
  return drain (SELF (dec)) ? GST_FLOW_OK : GST_FLOW_ERROR;
}

static gboolean
gst_mfc_dec_flush (GstVideoDecoder * dec)
{
  session_close (SELF (dec));   /* reopened on the next (key) frame */
  return TRUE;
}

static gboolean
gst_mfc_dec_open (GstVideoDecoder * dec)
{
  GstMfcDec *self = SELF (dec);
  struct v4l2_capability cap = { 0 };
  gboolean ok;
  int fd;
  if (!self->device)
    self->device = find_device ();
  if (!self->device)
    return FALSE;
  fd = open (self->device, O_RDWR | O_CLOEXEC);
  if (fd < 0) {
    GST_INFO_OBJECT (dec, "%s: %s", self->device, g_strerror (errno));
    return FALSE;
  }
  ok = ioctl (fd, VIDIOC_QUERYCAP, &cap) == 0 && !strcmp ((char *) cap.driver, "MFC");
  close (fd);
  return ok;
}

static gboolean
gst_mfc_dec_start (GstVideoDecoder * dec)
{
  GstMfcDec *self = SELF (dec);
  self->heap = open ("/dev/dma_heap/system", O_RDONLY | O_CLOEXEC);
  if (self->heap < 0) {
    GST_ERROR_OBJECT (self, "/dev/dma_heap/system: %s", g_strerror (errno));
    return FALSE;
  }
  self->heap_uncached = open ("/dev/dma_heap/system-uncached", O_RDONLY | O_CLOEXEC);
  g_atomic_int_set (&self->out_running, 1);
  self->out_thread = g_thread_new ("mfcdec-out", out_loop, self);
  return TRUE;
}

static gboolean
gst_mfc_dec_stop (GstVideoDecoder * dec)
{
  GstMfcDec *self = SELF (dec);
  /* the output thread first: it must not wait on a session being closed */
  if (self->out_thread) {
    g_atomic_int_set (&self->out_running, 0);
    g_thread_join (self->out_thread);
    self->out_thread = NULL;
  }
  session_close (self);
  if (self->out_state)
    gst_video_codec_state_unref (self->out_state);
  self->out_state = NULL;
  if (self->heap >= 0)
    close (self->heap);
  if (self->heap_uncached >= 0)
    close (self->heap_uncached);
  self->heap = self->heap_uncached = -1;
  return TRUE;
}

/* DMA-BUF output brings its own buffers; the base class still wants a pool, so an empty one */
static gboolean
gst_mfc_dec_decide_allocation (GstVideoDecoder * dec, GstQuery * query)
{
  if (SELF (dec)->dmabuf) {
    GstBufferPool *pool = gst_buffer_pool_new ();
    GstStructure *config = gst_buffer_pool_get_config (pool);
    GstCaps *caps = NULL;
    gst_query_parse_allocation (query, &caps, NULL);
    gst_buffer_pool_config_set_params (config, caps, 64, 0, 0);
    gst_buffer_pool_set_config (pool, config);
    if (gst_query_get_n_allocation_pools (query) > 0)
      gst_query_set_nth_allocation_pool (query, 0, pool, 64, 0, 0);
    else
      gst_query_add_allocation_pool (query, pool, 64, 0, 0);
    gst_object_unref (pool);
    return TRUE;
  }
  return GST_VIDEO_DECODER_CLASS (gst_mfc_dec_parent_class)->decide_allocation (dec, query);
}

static void
gst_mfc_dec_finalize (GObject * obj)
{
  GstMfcDec *self = SELF (obj);
  g_mutex_lock (&self->rel_lock);
  if (self->released)
    g_array_free (self->released, TRUE);
  self->released = NULL;
  g_mutex_unlock (&self->rel_lock);
  g_mutex_clear (&self->rel_lock);
  if (self->dmabuf_alloc)
    gst_object_unref (self->dmabuf_alloc);
  g_free (self->device);
  G_OBJECT_CLASS (gst_mfc_dec_parent_class)->finalize (obj);
}

static void
gst_mfc_dec_init (GstMfcDec * self)
{
  guint i;
  self->fd = -1;
  self->heap = self->heap_uncached = -1;
  for (i = 0; i < N_IN; i++)
    self->in[i].fd = -1;
  for (i = 0; i < MAX_OUT; i++)
    self->out[i].fd = -1;
  g_mutex_init (&self->rel_lock);
  self->released = g_array_new (FALSE, FALSE, sizeof (guint));
  self->dmabuf_alloc = gst_dmabuf_allocator_new ();
  gst_video_decoder_set_packetized (GST_VIDEO_DECODER (self), TRUE);
}

static void
gst_mfc_dec_class_init (GstMfcDecClass * klass)
{
  GstElementClass *ec = GST_ELEMENT_CLASS (klass);
  GstVideoDecoderClass *vc = GST_VIDEO_DECODER_CLASS (klass);
  gst_element_class_add_static_pad_template (ec, &sink_tmpl);
  gst_element_class_add_static_pad_template (ec, &src_tmpl);
  gst_element_class_set_static_metadata (ec, "Samsung MFC video decoder",
      "Codec/Decoder/Video/Hardware", "H.264 / HEVC / VP9 / VP8 decoding on Google Tensor's MFC", "enzimOS");
  vc->open = gst_mfc_dec_open;
  vc->start = gst_mfc_dec_start;
  vc->stop = gst_mfc_dec_stop;
  vc->set_format = gst_mfc_dec_set_format;
  vc->handle_frame = gst_mfc_dec_handle_frame;
  vc->finish = gst_mfc_dec_finish;
  vc->drain = gst_mfc_dec_drain;
  vc->flush = gst_mfc_dec_flush;
  vc->decide_allocation = gst_mfc_dec_decide_allocation;
  G_OBJECT_CLASS (klass)->finalize = gst_mfc_dec_finalize;
}

static gboolean
plugin_init (GstPlugin * plugin)
{
  gchar *dev;
  GST_DEBUG_CATEGORY_INIT (mfc_debug, "mfcdec", 0, "Samsung MFC decoder");
  /* registered whenever the node exists (the registry is cached per user, so not on whether
   * this user can open it now); open() checks access, and a decoder that fails to open makes
   * decodebin3 take the next (software) one */
  dev = find_device ();
  if (!dev)
    return TRUE;
  g_free (dev);
  return gst_element_register (plugin, "mfcdec", GST_RANK_PRIMARY + 10, gst_mfc_dec_get_type ());
}

#define PACKAGE "mfc"
GST_PLUGIN_DEFINE (GST_VERSION_MAJOR, GST_VERSION_MINOR, mfc, "Samsung MFC decoder",
    plugin_init, "0.1", "MIT/X11", PACKAGE, "https://github.com/enz1m")

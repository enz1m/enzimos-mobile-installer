/* msmvidcdec: hardware video decoder for Qualcomm's downstream msm_vidc V4L2
 * driver (4.19 kernels, e.g. SM8250). That driver is not a standard stateful
 * V4L2 decoder: buffers are V4L2_MEMORY_USERPTR carrying an ION dma-buf fd in
 * planes[].reserved[0], the capture format always has a second (extradata)
 * plane, and stream changes arrive as vendor events. A coded-size change
 * reported by the firmware (INSUFFICIENT) is handled the way the driver wants
 * it: flush the capture port, wait for FLUSH_DONE, replace the capture buffers;
 * the driver resumes the session on the capture STREAMON. Closing a session
 * that waits for that reconfiguration times out in the firmware, which then
 * restarts the whole video core (every Android codec session with it). */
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
#include <gst/gst.h>
#include <gst/video/video.h>
#include <gst/video/gstvideodecoder.h>
#include <gst/allocators/allocators.h>
#include <arm_neon.h>

GST_DEBUG_CATEGORY_STATIC (msmvidc_debug);
#define GST_CAT_DEFAULT msmvidc_debug

/* ION (staging uapi of 4.19) */
struct ion_allocation_data { guint64 len; guint32 heap_id_mask; guint32 flags; guint32 fd; guint32 unused; };
struct ion_heap_data { char name[32]; guint32 type; guint32 heap_id; guint32 r0, r1, r2; };
struct ion_heap_query { guint32 cnt; guint32 r0; guint64 heaps; guint32 r1, r2; };
#define ION_IOC_ALLOC _IOWR ('I', 0, struct ion_allocation_data)
#define ION_IOC_HEAP_QUERY _IOWR ('I', 8, struct ion_heap_query)
#define ION_FLAG_CACHED 1
/* msm_vidc vendor ABI */
#define MSM_EV_BASE (V4L2_EVENT_PRIVATE_START + 0x1000)
#define MSM_EV_FLUSH_DONE (MSM_EV_BASE + 1)
#define MSM_EV_SUFFICIENT (MSM_EV_BASE + 2)
#define MSM_EV_INSUFFICIENT (MSM_EV_BASE + 3)
#define MSM_EV_SYS_ERROR (MSM_EV_BASE + 5)
#define MSM_BUF_FLAG_EOS 0x02000000
#define N_IN 12
#define MAX_OUT 32
#define DEVICE "/dev/video32"

typedef struct { int fd; guint8 *p; gsize len; } IonMem;

typedef struct _GstMsmVidcDec {
  GstVideoDecoder parent;
  int ion, heap_mask;
  int fd;                       /* -1: no session */
  guint32 fourcc;
  gint width, height;           /* display size from caps */
  gint coded_w, coded_h;        /* what the session was opened with */
  gint stride, scanlines;
  guint ncp;
  IonMem in[N_IN];
  gboolean in_free[N_IN];
  IonMem out[MAX_OUT][2];
  guint nout;
  GstVideoCodecState *out_state;
  /* BGRx out (converted while copying, see out_format), and its matrix */
  gboolean rgb;
  /* Zero copy: the pictures go out as the decoder's own DMA-BUFs (WebKit's GPU-process compositor
   * imports them); a capture buffer goes back to the decoder when the last reference to its
   * memory is gone (`released`), unless the buffers were made again since (`gen`) */
  gboolean dmabuf;
  GstAllocator *dmabuf_alloc;
  guint gen;
  GMutex rel_lock;
  GArray *released;             /* (gen << 8 | index) */
  const struct Mat *yuv;
  gboolean eos_seen;
  /* pictures come out as soon as the firmware has them (not only when the next input goes in):
   * a thread waits on the device and pushes them, under the stream lock */
  GThread *out_thread;
  volatile gint out_running;
} GstMsmVidcDec;
typedef struct _GstMsmVidcDecClass { GstVideoDecoderClass parent_class; } GstMsmVidcDecClass;

G_DEFINE_TYPE (GstMsmVidcDec, gst_msm_vidc_dec, GST_TYPE_VIDEO_DECODER);
#define SELF(o) ((GstMsmVidcDec *) (o))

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
        GST_VIDEO_CAPS_MAKE ("{ NV12, BGRx }")));

/* The DMA-BUF caps the decoder offers: NV12, linear */
static GstCaps *
dmabuf_caps (void)
{
  return gst_caps_from_string ("video/x-raw(memory:DMABuf), format = (string) DMA_DRM, drm-format = (string) NV12");
}

/* What the pictures come out as. NV12 (what the hardware writes, a plain copy), except in WebKit's
 * web process. There, where WebKit's sink takes DMA-BUFs (its GPU process composites), the
 * decoder's own capture buffers go out as they are (linear NV12, uncached), each back to the
 * decoder when the last reference to it is gone. Otherwise its sink without GL takes only RGB,
 * which GStreamer's generic videoconvert makes at ~1 core for 1080p; converting here while copying
 * out of the decoder (NEON) costs a fraction of that, and videoconvert passes it through.
 * GST_MSMVIDC_FORMAT=NV12|BGRx|DMABUF overrides (DMABUF: where downstream takes it). */
static gboolean
want_rgb (void)
{
  static gint want = -1;
  if (want < 0) {
    const gchar *env = g_getenv ("GST_MSMVIDC_FORMAT");
    gchar comm[32] = { 0 };
    int f;
    want = 0;
    if (env) {
      want = g_ascii_strcasecmp (env, "BGRx") == 0 || g_ascii_strcasecmp (env, "DMABUF") == 0;
    } else if ((f = open ("/proc/self/comm", O_RDONLY | O_CLOEXEC)) >= 0) {
      if (read (f, comm, sizeof comm - 1) > 0)
        want = g_str_has_prefix (comm, "WPEWebProcess") || g_str_has_prefix (comm, "WebKitWebProces");
      close (f);
    }
  }
  return want;
}

/* YUV → RGB in Q6 fixed point: R = Y' + rv·V', G = Y' - gu·U' - gv·V', B = Y' + bu·U', with
 * Y' = ys·(Y - yo), U' = U - 128, V' = V - 128 (the range's scaling folded into the coefficients) */
struct Mat { int16_t ys, yo, rv, gu, gv, bu; };
static const struct Mat M601 = { 75, 16, 102, 25, 52, 129 };
static const struct Mat M709 = { 75, 16, 115, 14, 34, 135 };
static const struct Mat M2020 = { 75, 16, 107, 12, 42, 137 };
static const struct Mat M601F = { 64, 0, 90, 22, 46, 113 };
static const struct Mat M709F = { 64, 0, 101, 12, 30, 119 };
static const struct Mat M2020F = { 64, 0, 94, 11, 37, 120 };

/* The matrix of the stream (its caps' colorimetry; else BT.709 for HD, BT.601 below) */
static const struct Mat *
yuv_matrix (GstVideoCodecState * state, gint h)
{
  GstStructure *s = state->caps ? gst_caps_get_structure (state->caps, 0) : NULL;
  const gchar *c = s ? gst_structure_get_string (s, "colorimetry") : NULL;
  GstVideoColorimetry cm;
  gboolean full = FALSE;
  GstVideoColorMatrix m = h >= 720 ? GST_VIDEO_COLOR_MATRIX_BT709 : GST_VIDEO_COLOR_MATRIX_BT601;
  if (c && gst_video_colorimetry_from_string (&cm, c)) {
    if (cm.matrix == GST_VIDEO_COLOR_MATRIX_BT601 || cm.matrix == GST_VIDEO_COLOR_MATRIX_BT709
        || cm.matrix == GST_VIDEO_COLOR_MATRIX_BT2020)
      m = cm.matrix;
    full = cm.range == GST_VIDEO_COLOR_RANGE_0_255;
  }
  switch (m) {
    case GST_VIDEO_COLOR_MATRIX_BT2020:
      return full ? &M2020F : &M2020;
    case GST_VIDEO_COLOR_MATRIX_BT601:
      return full ? &M601F : &M601;
    default:
      return full ? &M709F : &M709;
  }
}

static inline guint8
clamp8 (int v)
{
  return v < 0 ? 0 : v > 255 ? 255 : v;
}

/* NV12 → BGRx (B, G, R, 0xff in memory), 16 pixels a step with NEON */
static void
nv12_to_bgrx (const guint8 * yp, int ys, const guint8 * uvp, int uvs, guint8 * dst, int ds,
    const struct Mat *m, int w, int h)
{
  const int16x8_t c128 = vdupq_n_s16 (128), yo = vdupq_n_s16 (m->yo);
  const uint8x16_t ff = vdupq_n_u8 (0xff);
  for (int row = 0; row < h; row++) {
    const guint8 *y = yp + (gsize) row * ys, *uv = uvp + (gsize) (row / 2) * uvs;
    guint8 *d = dst + (gsize) row * ds;
    int x = 0;
    for (; x + 16 <= w; x += 16) {
      uint8x16_t yv = vld1q_u8 (y + x);
      uint8x8x2_t c = vld2_u8 (uv + x);
      int16x8_t u = vsubq_s16 (vreinterpretq_s16_u16 (vmovl_u8 (c.val[0])), c128);
      int16x8_t v = vsubq_s16 (vreinterpretq_s16_u16 (vmovl_u8 (c.val[1])), c128);
      int16x8_t rv = vmulq_n_s16 (v, m->rv);
      int16x8_t gc = vaddq_s16 (vmulq_n_s16 (u, m->gu), vmulq_n_s16 (v, m->gv));
      int16x8_t bu = vmulq_n_s16 (u, m->bu);
      /* each chroma sample covers two pixels */
      int16x8_t rv0 = vzip1q_s16 (rv, rv), rv1 = vzip2q_s16 (rv, rv);
      int16x8_t gc0 = vzip1q_s16 (gc, gc), gc1 = vzip2q_s16 (gc, gc);
      int16x8_t bu0 = vzip1q_s16 (bu, bu), bu1 = vzip2q_s16 (bu, bu);
      int16x8_t y0 = vmulq_n_s16 (vsubq_s16 (vreinterpretq_s16_u16 (vmovl_u8 (vget_low_u8 (yv))), yo), m->ys);
      int16x8_t y1 = vmulq_n_s16 (vsubq_s16 (vreinterpretq_s16_u16 (vmovl_high_u8 (yv)), yo), m->ys);
      uint8x16x4_t o;
      o.val[0] = vcombine_u8 (vqrshrun_n_s16 (vqaddq_s16 (y0, bu0), 6), vqrshrun_n_s16 (vqaddq_s16 (y1, bu1), 6));
      o.val[1] = vcombine_u8 (vqrshrun_n_s16 (vqsubq_s16 (y0, gc0), 6), vqrshrun_n_s16 (vqsubq_s16 (y1, gc1), 6));
      o.val[2] = vcombine_u8 (vqrshrun_n_s16 (vqaddq_s16 (y0, rv0), 6), vqrshrun_n_s16 (vqaddq_s16 (y1, rv1), 6));
      o.val[3] = ff;
      vst4q_u8 (d + x * 4, o);
    }
    for (; x < w; x++) {
      int yy = (y[x] - m->yo) * m->ys, u = uv[x & ~1] - 128, v = uv[(x & ~1) + 1] - 128;
      d[x * 4 + 0] = clamp8 ((yy + m->bu * u + 32) >> 6);
      d[x * 4 + 1] = clamp8 ((yy - m->gu * u - m->gv * v + 32) >> 6);
      d[x * 4 + 2] = clamp8 ((yy + m->rv * v + 32) >> 6);
      d[x * 4 + 3] = 0xff;
    }
  }
}

static gboolean
ion_alloc (GstMsmVidcDec * self, gsize len, guint flags, IonMem * m)
{
  struct ion_allocation_data a = { 0 };
  a.len = (len + 4095) & ~(gsize) 4095;
  a.heap_id_mask = self->heap_mask;
  a.flags = flags;
  if (ioctl (self->ion, ION_IOC_ALLOC, &a) < 0)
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
ion_free (IonMem * m)
{
  if (m->fd >= 0) {
    munmap (m->p, m->len);
    close (m->fd);
  }
  m->fd = -1;
}

static void
session_close (GstMsmVidcDec * self)
{
  guint i, p;
  if (self->fd >= 0) {
    int t = V4L2_BUF_TYPE_VIDEO_OUTPUT_MPLANE;
    ioctl (self->fd, VIDIOC_STREAMOFF, &t);
    t = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
    ioctl (self->fd, VIDIOC_STREAMOFF, &t);
    close (self->fd);
    self->fd = -1;
  }
  for (i = 0; i < N_IN; i++)
    ion_free (&self->in[i]);
  for (i = 0; i < MAX_OUT; i++)
    for (p = 0; p < 2; p++)
      ion_free (&self->out[i][p]);
  self->nout = 0;
  g_mutex_lock (&self->rel_lock);
  self->gen++;
  g_mutex_unlock (&self->rel_lock);
}

/* A picture handed out as a DMA-BUF: its memory is gone, the capture buffer can be filled again */
typedef struct
{
  GstMsmVidcDec *self;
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
cap_queue (GstMsmVidcDec * self, guint i)
{
  struct v4l2_plane pl[2] = { {0} };
  struct v4l2_buffer b = { 0 };
  guint p;
  b.index = i;
  b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
  b.memory = V4L2_MEMORY_USERPTR;
  b.length = self->ncp;
  b.m.planes = pl;
  for (p = 0; p < self->ncp; p++) {
    pl[p].m.userptr = (unsigned long) self->out[i][p].p;
    pl[p].length = self->out[i][p].len;
    pl[p].reserved[0] = self->out[i][p].fd;
  }
  return ioctl (self->fd, VIDIOC_QBUF, &b) == 0;
}

/* (Re)create the capture buffers for a coded size and stream them on. */
static gboolean
cap_realloc (GstMsmVidcDec * self, gint cw, gint ch, gint min_count)
{
  struct v4l2_format fc = { 0 };
  struct v4l2_requestbuffers rb = { 0 };
  struct v4l2_control mc = { V4L2_CID_MIN_BUFFERS_FOR_CAPTURE, 0 };
  int t = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
  guint i, p;

  if (self->nout) {
    ioctl (self->fd, VIDIOC_STREAMOFF, &t);
    rb.type = t;
    rb.memory = V4L2_MEMORY_USERPTR;
    ioctl (self->fd, VIDIOC_REQBUFS, &rb);
    for (i = 0; i < MAX_OUT; i++)
      for (p = 0; p < 2; p++)
        ion_free (&self->out[i][p]);
    self->nout = 0;
  }
  g_mutex_lock (&self->rel_lock);
  self->gen++;
  if (self->released)
    g_array_set_size (self->released, 0);
  g_mutex_unlock (&self->rel_lock);
  fc.type = t;
  fc.fmt.pix_mp.width = cw;
  fc.fmt.pix_mp.height = ch;
  fc.fmt.pix_mp.pixelformat = V4L2_PIX_FMT_NV12;
  fc.fmt.pix_mp.num_planes = 2;
  if (ioctl (self->fd, VIDIOC_S_FMT, &fc) < 0 || ioctl (self->fd, VIDIOC_G_FMT, &fc) < 0)
    return FALSE;
  self->ncp = MIN (fc.fmt.pix_mp.num_planes, 2);
  self->stride = fc.fmt.pix_mp.plane_fmt[0].bytesperline;
  self->scanlines = fc.fmt.pix_mp.plane_fmt[0].reserved[0];
  ioctl (self->fd, VIDIOC_G_CTRL, &mc);
  memset (&rb, 0, sizeof rb);
  /* (a few more when downstream holds pictures: WebKit and its compositor keep two or three) */
  rb.count = MIN (MAX (MAX (mc.value, min_count), 8) + (self->dmabuf ? 8 : 4), MAX_OUT);
  rb.type = t;
  rb.memory = V4L2_MEMORY_USERPTR;
  if (ioctl (self->fd, VIDIOC_REQBUFS, &rb) < 0)
    return FALSE;
  self->nout = MIN (rb.count, MAX_OUT);
  for (i = 0; i < self->nout; i++)
    for (p = 0; p < self->ncp; p++)
      /* (cached where the CPU copies out; uncached as DMA-BUFs, else every GPU import cleans the caches) */
      if (!ion_alloc (self, fc.fmt.pix_mp.plane_fmt[p].sizeimage, self->dmabuf ? 0 : ION_FLAG_CACHED, &self->out[i][p]))
        return FALSE;
  if (ioctl (self->fd, VIDIOC_STREAMON, &t) < 0)
    return FALSE;
  for (i = 0; i < self->nout; i++)
    if (!cap_queue (self, i))
      return FALSE;
  self->coded_w = cw;
  self->coded_h = ch;
  GST_INFO_OBJECT (self, "capture %dx%d: stride %d scanlines %d, %u buffers",
      cw, ch, self->stride, self->scanlines, self->nout);
  return TRUE;
}

static gboolean
session_open (GstMsmVidcDec * self, gint cw, gint ch)
{
  struct v4l2_format fo = { 0 };
  struct v4l2_requestbuffers rb = { 0 };
  guint i, e;
  int t;

  self->fd = open (DEVICE, O_RDWR | O_NONBLOCK | O_CLOEXEC);
  if (self->fd < 0) {
    GST_ERROR_OBJECT (self, "open %s: %s", DEVICE, g_strerror (errno));
    return FALSE;
  }
  for (e = 1; e <= 12; e++) {
    struct v4l2_event_subscription s = { 0 };
    s.type = MSM_EV_BASE + e;
    ioctl (self->fd, VIDIOC_SUBSCRIBE_EVENT, &s);
  }
  fo.type = V4L2_BUF_TYPE_VIDEO_OUTPUT_MPLANE;
  fo.fmt.pix_mp.width = cw;
  fo.fmt.pix_mp.height = ch;
  fo.fmt.pix_mp.pixelformat = self->fourcc;
  fo.fmt.pix_mp.num_planes = 1;
  if (ioctl (self->fd, VIDIOC_S_FMT, &fo) < 0 || ioctl (self->fd, VIDIOC_G_FMT, &fo) < 0)
    goto fail;
  rb.count = N_IN;
  rb.type = V4L2_BUF_TYPE_VIDEO_OUTPUT_MPLANE;
  rb.memory = V4L2_MEMORY_USERPTR;
  if (ioctl (self->fd, VIDIOC_REQBUFS, &rb) < 0 || rb.count < N_IN)
    goto fail;
  for (i = 0; i < N_IN; i++) {
    if (!ion_alloc (self, fo.fmt.pix_mp.plane_fmt[0].sizeimage, 0, &self->in[i]))
      goto fail;
    self->in_free[i] = TRUE;
  }
  t = V4L2_BUF_TYPE_VIDEO_OUTPUT_MPLANE;
  if (ioctl (self->fd, VIDIOC_STREAMON, &t) < 0)
    goto fail;
  /* the capture port streams from the start: the session (and its events) only begins then */
  if (!cap_realloc (self, cw, ch, 0))
    goto fail;
  self->eos_seen = FALSE;
  return TRUE;
fail:
  GST_ERROR_OBJECT (self, "session setup failed: %s", g_strerror (errno));
  session_close (self);
  return FALSE;
}

/* INSUFFICIENT: flush the capture port, wait for FLUSH_DONE, then new capture buffers. */
static gboolean
reconfigure (GstMsmVidcDec * self, gint cw, gint ch, gint min_count)
{
  struct v4l2_decoder_cmd c = { 0 };
  struct v4l2_plane pl[2];
  struct v4l2_buffer b;
  struct v4l2_event ev;
  gint64 deadline = g_get_monotonic_time () + 2 * G_TIME_SPAN_SECOND;
  gboolean flushed = FALSE;

  GST_INFO_OBJECT (self, "coded size %dx%d: reconfiguring the capture port", cw, ch);
  c.cmd = 4;                    /* V4L2_CMD_FLUSH (msm_vidc) */
  c.flags = 2;                  /* V4L2_CMD_FLUSH_CAPTURE */
  if (ioctl (self->fd, VIDIOC_DECODER_CMD, &c) < 0)
    return FALSE;
  while (!flushed && g_get_monotonic_time () < deadline) {
    struct pollfd pf = { self->fd, POLLIN | POLLOUT | POLLPRI, 0 };
    if (poll (&pf, 1, 100) <= 0)
      continue;
    memset (&b, 0, sizeof b);
    b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
    b.memory = V4L2_MEMORY_USERPTR;
    b.length = self->ncp;
    b.m.planes = pl;
    while (ioctl (self->fd, VIDIOC_DQBUF, &b) == 0);    /* returned unfilled */
    memset (&b, 0, sizeof b);
    b.type = V4L2_BUF_TYPE_VIDEO_OUTPUT_MPLANE;
    b.memory = V4L2_MEMORY_USERPTR;
    b.length = 1;
    b.m.planes = pl;
    while (ioctl (self->fd, VIDIOC_DQBUF, &b) == 0)
      self->in_free[b.index] = TRUE;
    while (ioctl (self->fd, VIDIOC_DQEVENT, &ev) == 0)
      if (ev.type == MSM_EV_FLUSH_DONE)
        flushed = TRUE;
  }
  if (!flushed) {
    /* do not close here: see the header comment */
    GST_ERROR_OBJECT (self, "capture flush timed out");
    return FALSE;
  }
  return cap_realloc (self, cw, ch, min_count);
}

static gboolean
queue_input (GstMsmVidcDec * self, guint i, GstVideoCodecFrame * frame)
{
  struct v4l2_plane pl[1] = { {0} };
  struct v4l2_buffer b = { 0 };
  GstMapInfo map;
  b.index = i;
  b.type = V4L2_BUF_TYPE_VIDEO_OUTPUT_MPLANE;
  b.memory = V4L2_MEMORY_USERPTR;
  b.length = 1;
  b.m.planes = pl;
  pl[0].m.userptr = (unsigned long) self->in[i].p;
  pl[0].length = self->in[i].len;
  pl[0].reserved[0] = self->in[i].fd;
  if (frame) {
    if (!frame->input_buffer || !gst_buffer_map (frame->input_buffer, &map, GST_MAP_READ))
      return FALSE;
    if (map.size > self->in[i].len) {
      gst_buffer_unmap (frame->input_buffer, &map);
      return FALSE;
    }
    memcpy (self->in[i].p, map.data, map.size);
    pl[0].bytesused = map.size;
    gst_buffer_unmap (frame->input_buffer, &map);
    /* the frame number travels in the timestamp and comes back on the picture */
    b.timestamp.tv_sec = frame->system_frame_number / 1000000;
    b.timestamp.tv_usec = frame->system_frame_number % 1000000;
  } else {
    b.flags = MSM_BUF_FLAG_EOS;
  }
  if (ioctl (self->fd, VIDIOC_QBUF, &b) < 0)
    return FALSE;
  self->in_free[i] = FALSE;
  return TRUE;
}

/* The capture buffers downstream let go of go back to the decoder */
static void
requeue_released (GstMsmVidcDec * self)
{
  guint k;
  g_mutex_lock (&self->rel_lock);
  if (self->released && self->fd >= 0)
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
push_dmabuf (GstMsmVidcDec * self, GstVideoCodecFrame * frame, guint i, gboolean * held)
{
  GstVideoDecoder *dec = GST_VIDEO_DECODER (self);
  GstBuffer *buf = gst_buffer_new ();
  int fd = dup (self->out[i][0].fd);
  GstMemory *mem;
  gsize offset[GST_VIDEO_MAX_PLANES] = { 0, (gsize) self->stride * self->scanlines };
  gint stride[GST_VIDEO_MAX_PLANES] = { self->stride, self->stride };
  Release *r;

  if (fd < 0) {
    gst_buffer_unref (buf);
    gst_video_decoder_drop_frame (dec, frame);
    return GST_FLOW_ERROR;
  }
  mem = gst_dmabuf_allocator_alloc (self->dmabuf_alloc, fd, self->out[i][0].len);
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

static GstFlowReturn
push_picture (GstMsmVidcDec * self, guint i, guint32 sfn, gboolean * held)
{
  GstVideoDecoder *dec = GST_VIDEO_DECODER (self);
  GstVideoCodecFrame *frame = gst_video_decoder_get_frame (dec, sfn);
  GstFlowReturn ret = GST_FLOW_OK;
  GstVideoFrame vf;
  struct dma_buf_sync s = { 0 };
  const guint8 *y, *uv;
  gint row, w, h;

  if (!frame)                   /* already pushed before a session restart */
    return GST_FLOW_OK;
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
  ioctl (self->out[i][0].fd, DMA_BUF_IOCTL_SYNC, &s);
  w = MIN (GST_VIDEO_FRAME_WIDTH (&vf), self->stride);
  h = GST_VIDEO_FRAME_HEIGHT (&vf);
  y = self->out[i][0].p;
  uv = y + (gsize) self->stride * self->scanlines;
  if (self->rgb) {
    nv12_to_bgrx (y, self->stride, uv, self->stride, GST_VIDEO_FRAME_PLANE_DATA (&vf, 0),
        GST_VIDEO_FRAME_PLANE_STRIDE (&vf, 0), self->yuv, w, h);
    h = 0;                      /* (no NV12 copy) */
  }
  for (row = 0; row < h; row++)
    memcpy ((guint8 *) GST_VIDEO_FRAME_PLANE_DATA (&vf, 0) + row * GST_VIDEO_FRAME_PLANE_STRIDE (&vf, 0),
        y + (gsize) row * self->stride, w);
  for (row = 0; row < (h + 1) / 2; row++)
    memcpy ((guint8 *) GST_VIDEO_FRAME_PLANE_DATA (&vf, 1) + row * GST_VIDEO_FRAME_PLANE_STRIDE (&vf, 1),
        uv + (gsize) row * self->stride, w);
  s.flags = DMA_BUF_SYNC_END | DMA_BUF_SYNC_READ;
  ioctl (self->out[i][0].fd, DMA_BUF_IOCTL_SYNC, &s);
  gst_video_frame_unmap (&vf);
  return gst_video_decoder_finish_frame (dec, frame);
}

/* Dequeue whatever is ready; wait up to timeout_ms for something. Returns FALSE on a fatal error. */
static gboolean
service (GstMsmVidcDec * self, int timeout_ms, GstFlowReturn * flow)
{
  struct pollfd pf = { self->fd, POLLIN | POLLOUT | POLLPRI, 0 };
  struct v4l2_plane pl[2];
  struct v4l2_buffer b;

  requeue_released (self);
  if (poll (&pf, 1, timeout_ms) <= 0)
    return TRUE;
  if (pf.revents & POLLPRI) {
    struct v4l2_event ev;
    while (ioctl (self->fd, VIDIOC_DQEVENT, &ev) == 0) {
      guint32 *d = (guint32 *) ev.u.data;
      GST_INFO_OBJECT (self, "event %u (%ux%u)", ev.type - MSM_EV_BASE, d[1], d[0]);
      if (ev.type == MSM_EV_INSUFFICIENT)
        return reconfigure (self, d[1], d[0], d[5]);
      if (ev.type == MSM_EV_SYS_ERROR) {
        GST_ERROR_OBJECT (self, "video firmware error");
        return FALSE;
      }
      if (ev.type != MSM_EV_SUFFICIENT) {
        GST_ERROR_OBJECT (self, "unsupported stream (event %u)", ev.type - MSM_EV_BASE);
        return FALSE;
      }
    }
  }
  if (pf.revents & POLLOUT) {
    memset (&b, 0, sizeof b);
    b.type = V4L2_BUF_TYPE_VIDEO_OUTPUT_MPLANE;
    b.memory = V4L2_MEMORY_USERPTR;
    b.length = 1;
    b.m.planes = pl;
    while (ioctl (self->fd, VIDIOC_DQBUF, &b) == 0)
      self->in_free[b.index] = TRUE;
  }
  if (pf.revents & POLLIN) {
    for (;;) {
      memset (&b, 0, sizeof b);
      memset (pl, 0, sizeof pl);
      b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
      b.memory = V4L2_MEMORY_USERPTR;
      b.length = self->ncp;
      b.m.planes = pl;
      gboolean held = FALSE;
      if (ioctl (self->fd, VIDIOC_DQBUF, &b) < 0)
        break;
      if (pl[0].bytesused && *flow == GST_FLOW_OK)
        *flow = push_picture (self, b.index,
            (guint32) (b.timestamp.tv_sec * 1000000 + b.timestamp.tv_usec), &held);
      if (b.flags & MSM_BUF_FLAG_EOS)
        self->eos_seen = TRUE;
      /* (one handed out comes back when downstream lets go of it) */
      if (!held && !cap_queue (self, b.index))
        return FALSE;
    }
  }
  if (pf.revents & POLLERR)
    return FALSE;
  return TRUE;
}

static gint
free_input (GstMsmVidcDec * self)
{
  guint i;
  for (i = 0; i < N_IN; i++)
    if (self->in_free[i])
      return i;
  return -1;
}

static gboolean
submit (GstMsmVidcDec * self, GstVideoCodecFrame * frame, GstFlowReturn * flow)
{
  gint i, tries = 0;
  while ((i = free_input (self)) < 0) {
    if (!service (self, 100, flow) || ++tries > 50)
      return FALSE;
    if (self->fd < 0)
      return FALSE;
  }
  return queue_input (self, i, frame);
}

static gboolean
drain (GstMsmVidcDec * self)
{
  GstFlowReturn flow = GST_FLOW_OK;
  gint waited = 0;
  if (self->fd < 0)
    return TRUE;
  if (!submit (self, NULL, &flow))
    return FALSE;
  while (!self->eos_seen && waited < 2000 && self->fd >= 0) {
    if (!service (self, 50, &flow))
      return FALSE;
    waited += 50;
  }
  /* the session is finished after an EOS: the next frame opens a new one */
  session_close (self);
  return TRUE;
}

/* The output thread: waits for decoded pictures (or events) and hands them on. The session is
 * only touched under the stream lock, and only if it is still the one waited on. */
static gpointer
out_loop (gpointer data)
{
  GstMsmVidcDec *self = data;
  GstVideoDecoder *dec = GST_VIDEO_DECODER (self);
  while (g_atomic_int_get (&self->out_running)) {
    int fd = g_atomic_int_get (&self->fd);
    struct pollfd pf;
    if (fd < 0) {
      g_usleep (10000);
      continue;
    }
    /* (pictures downstream let go of go back first: without them the decoder may have none to fill) */
    if (self->dmabuf && g_rec_mutex_trylock (&dec->stream_lock)) {
      if (self->fd == fd)
        requeue_released (self);
      g_rec_mutex_unlock (&dec->stream_lock);
    }
    pf.fd = fd;
    pf.events = POLLIN | POLLPRI;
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
gst_msm_vidc_dec_handle_frame (GstVideoDecoder * dec, GstVideoCodecFrame * frame)
{
  GstMsmVidcDec *self = SELF (dec);
  GstFlowReturn flow = GST_FLOW_OK;

  if (self->fd < 0) {
    gint cw = self->width, ch = self->height;
    /* H.264 codes whole macroblocks: open with the coded size so the firmware needs no reconfiguration */
    if (self->fourcc == V4L2_PIX_FMT_H264) {
      cw = GST_ROUND_UP_16 (cw);
      ch = GST_ROUND_UP_16 (ch);
    }
    if (!session_open (self, cw, ch))
      goto error;
  }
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
gst_msm_vidc_dec_set_format (GstVideoDecoder * dec, GstVideoCodecState * state)
{
  GstMsmVidcDec *self = SELF (dec);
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
  /* NV12 output only: no 10-bit / 4:4:4 profiles. The pad template names the profiles, so a
   * stream that says it is 10-bit goes to a software decoder; a profile told only here (demuxers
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
  self->rgb = FALSE;
  self->dmabuf = FALSE;
  if (want_rgb ()) {
    /* zero copy first, where what follows takes DMA-BUFs (WebKit's sink, when its GPU process
     * composites) */
    GstCaps *dc = dmabuf_caps ();
    GstCaps *peer = gst_pad_peer_query_caps (GST_VIDEO_DECODER_SRC_PAD (dec), dc);
    const gchar *env = g_getenv ("GST_MSMVIDC_FORMAT");
    self->dmabuf = peer && !gst_caps_is_empty (peer) && !(env && g_ascii_strcasecmp (env, "BGRx") == 0);
    gst_caps_unref (dc);
    if (peer)
      gst_caps_unref (peer);
  }
  if (want_rgb () && !self->dmabuf) {
    /* only when what follows takes it (a converter passes it through) */
    GstCaps *rgb = gst_caps_new_simple ("video/x-raw", "format", G_TYPE_STRING, "BGRx", NULL);
    GstCaps *peer = gst_pad_peer_query_caps (GST_VIDEO_DECODER_SRC_PAD (dec), rgb);
    self->rgb = peer && !gst_caps_is_empty (peer);
    gst_caps_unref (rgb);
    if (peer)
      gst_caps_unref (peer);
  }
  self->yuv = yuv_matrix (state, h);
  out = gst_video_decoder_set_output_state (dec, self->rgb ? GST_VIDEO_FORMAT_BGRx : GST_VIDEO_FORMAT_NV12,
      w, h, state);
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
  GST_INFO_OBJECT (self, "output %s", self->dmabuf ? "DMA-BUF NV12 (no copy)" : self->rgb ? "BGRx (converted here)" : "NV12");
  if (self->out_state)
    gst_video_codec_state_unref (self->out_state);
  self->out_state = out;        /* its info maps the output frames */
  return gst_video_decoder_negotiate (dec);
}

static GstFlowReturn
gst_msm_vidc_dec_finish (GstVideoDecoder * dec)
{
  return drain (SELF (dec)) ? GST_FLOW_OK : GST_FLOW_ERROR;
}

static GstFlowReturn
gst_msm_vidc_dec_drain (GstVideoDecoder * dec)
{
  return drain (SELF (dec)) ? GST_FLOW_OK : GST_FLOW_ERROR;
}

static gboolean
gst_msm_vidc_dec_flush (GstVideoDecoder * dec)
{
  GstMsmVidcDec *self = SELF (dec);
  session_close (self);         /* reopened on the next (key) frame */
  return TRUE;
}

static gboolean
gst_msm_vidc_dec_open (GstVideoDecoder * dec)
{
  struct v4l2_capability cap = { 0 };
  int fd = open (DEVICE, O_RDWR | O_CLOEXEC);
  gboolean ok;
  if (fd < 0) {
    GST_INFO_OBJECT (dec, "%s: %s", DEVICE, g_strerror (errno));
    return FALSE;
  }
  ok = ioctl (fd, VIDIOC_QUERYCAP, &cap) == 0 && !strcmp ((char *) cap.card, "msm_vidc_vdec");
  close (fd);
  return ok;
}

static gboolean
gst_msm_vidc_dec_start (GstVideoDecoder * dec)
{
  GstMsmVidcDec *self = SELF (dec);
  struct ion_heap_data hd[32];
  struct ion_heap_query q = { 0 };
  guint i;

  self->ion = open ("/dev/ion", O_RDONLY | O_CLOEXEC);
  if (self->ion < 0)
    return FALSE;
  q.cnt = 32;
  q.heaps = (guintptr) hd;
  if (ioctl (self->ion, ION_IOC_HEAP_QUERY, &q) < 0)
    return FALSE;
  for (i = 0; i < q.cnt; i++)
    if (!strcmp (hd[i].name, "system"))
      self->heap_mask = 1u << hd[i].heap_id;
  if (!self->heap_mask)
    return FALSE;
  g_atomic_int_set (&self->out_running, 1);
  self->out_thread = g_thread_new ("msmvidc-out", out_loop, self);
  return TRUE;
}

static gboolean
gst_msm_vidc_dec_stop (GstVideoDecoder * dec)
{
  GstMsmVidcDec *self = SELF (dec);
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
  if (self->ion >= 0)
    close (self->ion);
  self->ion = -1;
  return TRUE;
}

/* DMA-BUF output brings its own buffers; the base class still wants a pool, so an empty one */
static gboolean
gst_msm_vidc_dec_decide_allocation (GstVideoDecoder * dec, GstQuery * query)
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
  return GST_VIDEO_DECODER_CLASS (gst_msm_vidc_dec_parent_class)->decide_allocation (dec, query);
}

static void
gst_msm_vidc_dec_finalize (GObject * obj)
{
  GstMsmVidcDec *self = SELF (obj);
  g_mutex_lock (&self->rel_lock);
  if (self->released)
    g_array_free (self->released, TRUE);
  self->released = NULL;
  g_mutex_unlock (&self->rel_lock);
  g_mutex_clear (&self->rel_lock);
  if (self->dmabuf_alloc)
    gst_object_unref (self->dmabuf_alloc);
  G_OBJECT_CLASS (gst_msm_vidc_dec_parent_class)->finalize (obj);
}

static void
gst_msm_vidc_dec_init (GstMsmVidcDec * self)
{
  guint i, p;
  self->fd = -1;
  self->ion = -1;
  for (i = 0; i < N_IN; i++)
    self->in[i].fd = -1;
  for (i = 0; i < MAX_OUT; i++)
    for (p = 0; p < 2; p++)
      self->out[i][p].fd = -1;
  g_mutex_init (&self->rel_lock);
  self->released = g_array_new (FALSE, FALSE, sizeof (guint));
  self->dmabuf_alloc = gst_dmabuf_allocator_new ();
  gst_video_decoder_set_packetized (GST_VIDEO_DECODER (self), TRUE);
}

static void
gst_msm_vidc_dec_class_init (GstMsmVidcDecClass * klass)
{
  GstElementClass *ec = GST_ELEMENT_CLASS (klass);
  GstVideoDecoderClass *vc = GST_VIDEO_DECODER_CLASS (klass);
  gst_element_class_add_static_pad_template (ec, &sink_tmpl);
  gst_element_class_add_static_pad_template (ec, &src_tmpl);
  gst_element_class_set_static_metadata (ec, "Qualcomm msm_vidc video decoder",
      "Codec/Decoder/Video/Hardware", "H.264 / HEVC / VP9 / VP8 decoding on msm_vidc", "enzimOS");
  vc->open = gst_msm_vidc_dec_open;
  vc->start = gst_msm_vidc_dec_start;
  vc->stop = gst_msm_vidc_dec_stop;
  vc->set_format = gst_msm_vidc_dec_set_format;
  vc->handle_frame = gst_msm_vidc_dec_handle_frame;
  vc->finish = gst_msm_vidc_dec_finish;
  vc->drain = gst_msm_vidc_dec_drain;
  vc->flush = gst_msm_vidc_dec_flush;
  vc->decide_allocation = gst_msm_vidc_dec_decide_allocation;
  G_OBJECT_CLASS (klass)->finalize = gst_msm_vidc_dec_finalize;
}

static gboolean
plugin_init (GstPlugin * plugin)
{
  GST_DEBUG_CATEGORY_INIT (msmvidc_debug, "msmvidcdec", 0, "msm_vidc decoder");
  /* registered whenever the node exists (the registry is cached per user, so not
   * on whether this user can open it now); open() checks access, and a decoder
   * that fails to open makes decodebin3 take the next (software) one */
  if (!g_file_test (DEVICE, G_FILE_TEST_EXISTS))
    return TRUE;
  return gst_element_register (plugin, "msmvidcdec", GST_RANK_PRIMARY + 10, gst_msm_vidc_dec_get_type ());
}

#define PACKAGE "msmvidc"
GST_PLUGIN_DEFINE (GST_VERSION_MAJOR, GST_VERSION_MINOR, msmvidc, "Qualcomm msm_vidc decoder",
    plugin_init, "0.1", "MIT/X11", PACKAGE, "https://github.com/enz1m")

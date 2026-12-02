/*
 * A userspace stand-in for libevdi (DisplayLink's kernel-side helper library), so DisplayLink's
 * own DisplayLinkManager can drive a DisplayLink dock from the phone, whose kernel only loads
 * modules signed with its build key (the evdi kernel module can't load).
 *
 * DisplayLinkManager dlopen()s libevdi.so.1 and uses the 17 calls below. The real library talks
 * to /dev/dri/cardN of the evdi kernel module; here each "device" is a little state machine:
 *   evdi_connect(EDID)      → the monitor's preferred mode is announced (DPMS on, mode changed)
 *   evdi_request_update(id) → true when a new frame is waiting, else "update ready" comes later
 *   evdi_grab_pixels        → the frame copied into DisplayLinkManager's buffer
 * Events reach DisplayLinkManager through a pipe (evdi_get_event_ready's fd), as from the kernel.
 *
 * Frames: from ENZ_EVDI_FB, a file shared with the compositor (app/src/main/rust/src/desktop.rs):
 *   0 u32 width   4 u32 height   8 u32 serial   12 u32 flags       (compositor: each frame)
 *  16 u32 mode_w 20 u32 mode_h  24 u32 mode_seq 28 u32 connected   (this shim: the monitor)
 *  32 … pixels (flags: 1 = rows bottom-up, 2 = RGBA bytes, else XRGB8888); a new serial = a
 * new frame. Without the file: a moving test pattern.
 * Interface: evdi_lib.h of evdi 1.15 (LGPL-2.1, DisplayLink).
 */
#define _GNU_SOURCE
#include <fcntl.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

#define LIBEVDI_VERSION_MAJOR 1
#define LIBEVDI_VERSION_MINOR 15
#define LIBEVDI_VERSION_PATCH 1

struct evdi_lib_version { int version_major, version_minor, version_patchlevel; };
enum evdi_device_status { AVAILABLE, UNRECOGNIZED, NOT_PRESENT };
struct evdi_rect { int x1, y1, x2, y2; };
struct evdi_mode { int width, height, refresh_rate, bits_per_pixel; unsigned int pixel_format; };
struct evdi_buffer { int id; void *buffer; int width, height, stride; struct evdi_rect *rects; int rect_count; };
struct evdi_cursor_set { int32_t hot_x, hot_y; uint32_t width, height; uint8_t enabled; uint32_t buffer_length; uint32_t *buffer; uint32_t pixel_format, stride; };
struct evdi_cursor_move { int32_t x, y; };
struct evdi_ddcci_data { uint16_t address, flags; uint32_t buffer_length; uint8_t *buffer; };
struct evdi_event_context {
	void (*dpms_handler)(int, void *);
	void (*mode_changed_handler)(struct evdi_mode, void *);
	void (*update_ready_handler)(int, void *);
	void (*crtc_state_handler)(int, void *);
	void (*cursor_set_handler)(struct evdi_cursor_set, void *);
	void (*cursor_move_handler)(struct evdi_cursor_move, void *);
	void (*ddcci_data_handler)(struct evdi_ddcci_data, void *);
	void *user_data;
};
struct evdi_logging { void (*function)(void *, const char *, ...); void *user_data; };

#define DRM_FORMAT_XRGB8888 0x34325258u
#define MAX_BUFFERS 8
#define MAX_DEVICES 4

enum { EV_DPMS = 1, EV_MODE = 2, EV_UPDATE = 4, EV_CRTC = 8 };

struct evdi_device_context {
	int index;
	int pipe_r, pipe_w;
	pthread_mutex_t lock;
	unsigned pending;           /* EV_* waiting for evdi_handle_events */
	struct evdi_mode mode;
	struct evdi_buffer buffers[MAX_BUFFERS];
	int nbuffers;
	int to_update;              /* buffer id of the last request */
	bool want_update;           /* a request is waiting for a new frame */
	uint32_t grabbed_serial;    /* the frame last copied out */
	bool connected;
	pthread_t ticker;
	bool stop;
};

static struct evdi_device_context *devices[MAX_DEVICES];
static struct evdi_logging logger;

static void elog(const char *fmt, ...)
{
	char msg[512];
	va_list ap;
	va_start(ap, fmt);
	vsnprintf(msg, sizeof msg, fmt, ap);
	va_end(ap);
	if (logger.function)
		logger.function(logger.user_data, "%s", msg);
	fprintf(stderr, "[evdi-shim] %s\n", msg);
}

/* ── Frames ─────────────────────────────────────────────────────────────── */

struct fb_header {
	uint32_t width, height, serial, flags;
	uint32_t mode_w, mode_h, mode_seq, connected;
};
#define FB_BOTTOM_UP 1u
#define FB_RGBA 2u

static uint32_t pattern_serial(void)
{
	struct timespec t;
	clock_gettime(CLOCK_MONOTONIC, &t);
	return (uint32_t)(t.tv_sec * 30 + t.tv_nsec / 33333333); /* 30 fps */
}

/* The frame file mapped (re-mapped when it grows) */
static uint8_t *fb_map;
static size_t fb_len;
static pthread_mutex_t fb_lock = PTHREAD_MUTEX_INITIALIZER;

static struct fb_header *frame_header(void)
{
	const char *path = getenv("ENZ_EVDI_FB");
	if (!path)
		return NULL;
	pthread_mutex_lock(&fb_lock);
	struct stat st;
	if (stat(path, &st) == 0 && (size_t)st.st_size != fb_len) {
		if (fb_map)
			munmap((void *)fb_map, fb_len);
		fb_map = NULL;
		fb_len = 0;
		int fd = open(path, O_RDWR);
		if (fd >= 0) {
			void *m = mmap(NULL, st.st_size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
			close(fd);
			if (m != MAP_FAILED) {
				fb_map = m;
				fb_len = st.st_size;
			}
		}
	}
	struct fb_header *h = fb_len >= sizeof(struct fb_header) ? (void *)fb_map : NULL;
	pthread_mutex_unlock(&fb_lock);
	return h;
}

static uint32_t current_serial(void)
{
	const struct fb_header *h = frame_header();
	return h ? h->serial : pattern_serial();
}

/* Tell the compositor about the monitor (it renders at that size while `connected`) */
static void report_monitor(int w, int h, bool connected)
{
	struct fb_header *fh = frame_header();
	if (!fh)
		return;
	fh->mode_w = (uint32_t)w;
	fh->mode_h = (uint32_t)h;
	fh->mode_seq++;
	__atomic_store_n(&fh->connected, connected ? 1u : 0u, __ATOMIC_RELEASE);
}

/* Fill `b` with the current frame (scaled to fit when the sizes differ) */
static void fill(struct evdi_buffer *b, uint32_t serial)
{
	const struct fb_header *h = frame_header();
	if (h && !(h->width && h->height && fb_len >= sizeof *h + (size_t)h->width * h->height * 4)) {
		/* the compositor hasn't drawn for the monitor yet */
		for (int y = 0; y < b->height; y++)
			memset((uint8_t *)b->buffer + (size_t)y * b->stride, 0, (size_t)b->width * 4);
		return;
	}
	if (h) {
		const uint32_t *src = (const uint32_t *)(h + 1);
		const bool flip = h->flags & FB_BOTTOM_UP, rgba = h->flags & FB_RGBA;
		if ((int)h->width == b->width && (int)h->height == b->height) {
			/* the usual case: same size, a straight (swizzling) copy */
			for (int y = 0; y < b->height; y++) {
				uint32_t *row = (uint32_t *)((uint8_t *)b->buffer + (size_t)y * b->stride);
				const uint32_t *s = src + (size_t)(flip ? b->height - 1 - y : y) * h->width;
				if (!rgba) {
					memcpy(row, s, (size_t)b->width * 4);
					continue;
				}
				for (int x = 0; x < b->width; x++) {
					uint32_t p = s[x]; /* bytes R G B A → XRGB */
					row[x] = (p & 0xff) << 16 | (p & 0xff00) | (p >> 16 & 0xff);
				}
			}
			return;
		}
		/* letterboxed, nearest-neighbour: the compositor renders at the monitor's size anyway */
		double k = (double)b->width / h->width;
		if ((double)b->height / h->height < k)
			k = (double)b->height / h->height;
		int dw = (int)(h->width * k), dh = (int)(h->height * k);
		int ox = (b->width - dw) / 2, oy = (b->height - dh) / 2;
		for (int y = 0; y < b->height; y++) {
			uint32_t *row = (uint32_t *)((uint8_t *)b->buffer + (size_t)y * b->stride);
			int sy = (int)((y - oy) / k);
			for (int x = 0; x < b->width; x++) {
				int sx = (int)((x - ox) / k);
				if (y < oy || y >= oy + dh || x < ox || x >= ox + dw) {
					row[x] = 0;
					continue;
				}
				uint32_t p = src[(size_t)(flip ? (int)h->height - 1 - sy : sy) * h->width + sx];
				row[x] = rgba ? ((p & 0xff) << 16 | (p & 0xff00) | (p >> 16 & 0xff)) : p;
			}
		}
		return;
	}
	/* test pattern: a moving gradient, a band and a frame (proof the dock shows our pixels) */
	for (int y = 0; y < b->height; y++) {
		uint32_t *row = (uint32_t *)((uint8_t *)b->buffer + (size_t)y * b->stride);
		for (int x = 0; x < b->width; x++) {
			uint8_t r = (uint8_t)(x * 255 / b->width);
			uint8_t g = (uint8_t)(y * 255 / b->height);
			uint8_t bl = (uint8_t)(serial * 4);
			bool band = ((x + (int)serial * 8) / 64) % 2 == 0 && y > b->height / 2 - 40 && y < b->height / 2 + 40;
			bool edge = x < 8 || y < 8 || x >= b->width - 8 || y >= b->height - 8;
			row[x] = edge ? 0x00ffffff : band ? 0x00ffffff : (uint32_t)r << 16 | (uint32_t)g << 8 | bl;
		}
	}
}

/* ── Events ─────────────────────────────────────────────────────────────── */

static void post(struct evdi_device_context *d, unsigned ev)
{
	pthread_mutex_lock(&d->lock);
	d->pending |= ev;
	pthread_mutex_unlock(&d->lock);
	char c = 1;
	if (write(d->pipe_w, &c, 1) < 0) { /* full: DisplayLinkManager will read soon */ }
}

/* Watches for new frames while DisplayLinkManager waits for one */
static void *ticker(void *arg)
{
	struct evdi_device_context *d = arg;
	while (!d->stop) {
		usleep(8000);
		pthread_mutex_lock(&d->lock);
		bool fire = d->want_update && current_serial() != d->grabbed_serial;
		if (fire)
			d->want_update = false;
		pthread_mutex_unlock(&d->lock);
		if (fire)
			post(d, EV_UPDATE);
	}
	return NULL;
}

/* ── The API ────────────────────────────────────────────────────────────── */

void evdi_get_lib_version(struct evdi_lib_version *v)
{
	v->version_major = LIBEVDI_VERSION_MAJOR;
	v->version_minor = LIBEVDI_VERSION_MINOR;
	v->version_patchlevel = LIBEVDI_VERSION_PATCH;
}

void evdi_set_logging(struct evdi_logging l) { logger = l; }

enum evdi_device_status evdi_check_device(int device)
{
	return device >= 0 && device < MAX_DEVICES ? AVAILABLE : NOT_PRESENT;
}

int evdi_add_device(void) { return 1; }

static struct evdi_device_context *open_index(int i)
{
	if (i < 0 || i >= MAX_DEVICES)
		return NULL;
	if (devices[i])
		return devices[i];
	struct evdi_device_context *d = calloc(1, sizeof *d);
	int p[2];
	if (!d || pipe2(p, O_NONBLOCK | O_CLOEXEC) != 0) {
		free(d);
		return NULL;
	}
	d->index = i;
	d->pipe_r = p[0];
	d->pipe_w = p[1];
	d->to_update = -1;
	pthread_mutex_init(&d->lock, NULL);
	pthread_create(&d->ticker, NULL, ticker, d);
	devices[i] = d;
	elog("opened virtual device %d", i);
	return d;
}

struct evdi_device_context *evdi_open(int device) { return open_index(device); }

/* One virtual device per DisplayLink chip (DisplayLinkManager names its USB parent) */
struct evdi_device_context *evdi_open_attached_to_fixed(const char *parent, size_t len)
{
	elog("open attached to %.*s", (int)len, parent ? parent : "");
	for (int i = 0; i < MAX_DEVICES; i++)
		if (!devices[i])
			return open_index(i);
	return NULL;
}

struct evdi_device_context *evdi_open_attached_to(const char *parent)
{
	return evdi_open_attached_to_fixed(parent, parent ? strlen(parent) : 0);
}

void evdi_close(struct evdi_device_context *d)
{
	if (!d)
		return;
	d->stop = true;
	pthread_join(d->ticker, NULL);
	if (d->connected)
		report_monitor(0, 0, false);
	close(d->pipe_r);
	close(d->pipe_w);
	if (devices[d->index] == d)
		devices[d->index] = NULL;
	free(d);
}

/* The monitor's preferred mode: the EDID's first detailed timing */
static struct evdi_mode edid_mode(const unsigned char *e, unsigned len, uint32_t area_limit)
{
	struct evdi_mode m = { 1920, 1080, 60, 32, DRM_FORMAT_XRGB8888 };
	if (len >= 128) {
		const unsigned char *t = e + 54;
		unsigned clock = (t[0] | t[1] << 8) * 10000u;
		int w = t[2] | (t[4] & 0xf0) << 4, hb = t[3] | (t[4] & 0x0f) << 8;
		int h = t[5] | (t[7] & 0xf0) << 4, vb = t[6] | (t[7] & 0x0f) << 8;
		if (clock && w && h) {
			m.width = w;
			m.height = h;
			m.refresh_rate = (int)((double)clock / ((double)(w + hb) * (h + vb)) + 0.5);
		}
	}
	/* the dock's limit (USB 2: bandwidth): fall back to 1080p, then 720p */
	if (area_limit && (uint32_t)(m.width * m.height) > area_limit) {
		if (1920u * 1080 <= area_limit) { m.width = 1920; m.height = 1080; }
		else { m.width = 1280; m.height = 720; }
		m.refresh_rate = 60;
	}
	return m;
}

void evdi_connect2(struct evdi_device_context *d, const unsigned char *edid, const unsigned int len,
		   const uint32_t pixel_area_limit, const uint32_t pixel_per_second_limit)
{
	if (!d)
		return;
	d->mode = edid_mode(edid, len, pixel_area_limit);
	d->connected = true;
	elog("device %d connected: EDID %u bytes, area limit %u, rate limit %u → %dx%d@%d",
	     d->index, len, pixel_area_limit, pixel_per_second_limit, d->mode.width, d->mode.height, d->mode.refresh_rate);
	/* what a desktop compositor would do next: switch the output on in that mode */
	post(d, EV_DPMS | EV_CRTC | EV_MODE);
	report_monitor(d->mode.width, d->mode.height, true);
}

void evdi_connect(struct evdi_device_context *d, const unsigned char *edid, const unsigned int len,
		  const uint32_t sku_area_limit)
{
	evdi_connect2(d, edid, len, sku_area_limit, 0);
}

void evdi_disconnect(struct evdi_device_context *d)
{
	if (d) {
		d->connected = false;
		elog("device %d disconnected", d->index);
		report_monitor(0, 0, false);
	}
}

void evdi_enable_cursor_events(struct evdi_device_context *d, bool enable) { (void)d; (void)enable; }

void evdi_register_buffer(struct evdi_device_context *d, struct evdi_buffer b)
{
	pthread_mutex_lock(&d->lock);
	if (d->nbuffers < MAX_BUFFERS)
		d->buffers[d->nbuffers++] = b;
	pthread_mutex_unlock(&d->lock);
	elog("device %d buffer %d registered %dx%d stride %d", d->index, b.id, b.width, b.height, b.stride);
}

void evdi_unregister_buffer(struct evdi_device_context *d, int id)
{
	pthread_mutex_lock(&d->lock);
	for (int i = 0; i < d->nbuffers; i++)
		if (d->buffers[i].id == id) {
			d->buffers[i] = d->buffers[--d->nbuffers];
			break;
		}
	pthread_mutex_unlock(&d->lock);
}

bool evdi_request_update(struct evdi_device_context *d, int id)
{
	pthread_mutex_lock(&d->lock);
	d->to_update = id;
	bool ready = current_serial() != d->grabbed_serial;
	d->want_update = !ready;
	pthread_mutex_unlock(&d->lock);
	return ready;
}

void evdi_grab_pixels(struct evdi_device_context *d, struct evdi_rect *rects, int *num_rects)
{
	*num_rects = 0;
	pthread_mutex_lock(&d->lock);
	struct evdi_buffer *b = NULL;
	for (int i = 0; i < d->nbuffers; i++)
		if (d->buffers[i].id == d->to_update)
			b = &d->buffers[i];
	if (b) {
		uint32_t serial = current_serial();
		fill(b, serial);
		d->grabbed_serial = serial;
		rects[0] = (struct evdi_rect){ 0, 0, b->width, b->height };
		*num_rects = 1;
	}
	pthread_mutex_unlock(&d->lock);
}

void evdi_ddcci_response(struct evdi_device_context *d, const unsigned char *buffer, const uint32_t len, const bool result)
{
	(void)d; (void)buffer; (void)len; (void)result;
}

int evdi_get_event_ready(struct evdi_device_context *d) { return d->pipe_r; }

void evdi_handle_events(struct evdi_device_context *d, struct evdi_event_context *ctx)
{
	char drain[64];
	while (read(d->pipe_r, drain, sizeof drain) > 0) {
	}
	pthread_mutex_lock(&d->lock);
	unsigned ev = d->pending;
	d->pending = 0;
	int buf = d->to_update;
	struct evdi_mode mode = d->mode;
	pthread_mutex_unlock(&d->lock);
	if (!ctx)
		return;
	if ((ev & EV_DPMS) && ctx->dpms_handler)
		ctx->dpms_handler(0 /* DPMS on */, ctx->user_data);
	if ((ev & EV_CRTC) && ctx->crtc_state_handler)
		ctx->crtc_state_handler(0 /* on */, ctx->user_data);
	if ((ev & EV_MODE) && ctx->mode_changed_handler) {
		elog("device %d mode %dx%d@%d", d->index, mode.width, mode.height, mode.refresh_rate);
		ctx->mode_changed_handler(mode, ctx->user_data);
	}
	if ((ev & EV_UPDATE) && ctx->update_ready_handler)
		ctx->update_ready_handler(buf, ctx->user_data);
}

bool Xorg_running(void) { return false; }

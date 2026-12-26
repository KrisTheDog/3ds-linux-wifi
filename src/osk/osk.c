// SPDX-License-Identifier: GPL-2.0
/*
 * osk - on-screen keyboard for the Nintendo 3DS bottom screen
 *
 * Draws a keyboard on the bottom-screen framebuffer (ctr-lcd, 320x240 RGB565),
 * reads the touchscreen and types into the console through uinput.
 *
 * Shift/Ctrl/Alt: tap = next key only, tap again = locked, third tap = off.
 *
 * Test hooks (env): OSK_FB=<file> (raw 320x480 RGB565 instead of /dev/fbN),
 * OSK_TOUCH=<file of 16-byte input events>, OSK_DRYRUN=1 (print keys, no uinput).
 */
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>
#include <linux/fb.h>
#include <linux/input.h>
#include <linux/uinput.h>

#include "font8x8.h"

#define W 320
#define H 240
#define NROWS 6
#define ROW_H (H / NROWS)
#define UNITS 15.0f

/* The 32-bit ARM kernel's input_event is 16 bytes; musl's 64-bit time_t
 * would make <linux/input.h>'s struct 24 bytes, so spell it out. */
struct ev16 {
	uint32_t sec, usec;
	uint16_t type, code;
	int32_t value;
};

enum { M_SHIFT = 1, M_CTRL = 2, M_ALT = 4 };

struct key {
	const char *lbl, *slbl;
	int code;
	float w;
	int mod;
	int x, y, kw;		/* computed geometry */
};

#define K(l, s, c, w) { l, s, c, w, 0, 0, 0, 0 }
#define MOD(l, c, w, m) { l, NULL, c, w, m, 0, 0, 0 }
#define END { NULL, NULL, 0, 0, 0, 0, 0, 0 }

static struct key row0[] = {
	K("Esc", 0, KEY_ESC, 1.5), K("F1", 0, KEY_F1, 1), K("F2", 0, KEY_F2, 1),
	K("F3", 0, KEY_F3, 1), K("F4", 0, KEY_F4, 1), K("F5", 0, KEY_F5, 1),
	K("F6", 0, KEY_F6, 1), K("F7", 0, KEY_F7, 1), K("F8", 0, KEY_F8, 1),
	K("F9", 0, KEY_F9, 1), K("F10", 0, KEY_F10, 1), K("F11", 0, KEY_F11, 1),
	K("F12", 0, KEY_F12, 1), K("Del", 0, KEY_DELETE, 1.5), END
};
static struct key row1[] = {
	K("`", "~", KEY_GRAVE, 1), K("1", "!", KEY_1, 1), K("2", "@", KEY_2, 1),
	K("3", "#", KEY_3, 1), K("4", "$", KEY_4, 1), K("5", "%", KEY_5, 1),
	K("6", "^", KEY_6, 1), K("7", "&", KEY_7, 1), K("8", "*", KEY_8, 1),
	K("9", "(", KEY_9, 1), K("0", ")", KEY_0, 1), K("-", "_", KEY_MINUS, 1),
	K("=", "+", KEY_EQUAL, 1), K("Bksp", 0, KEY_BACKSPACE, 2), END
};
static struct key row2[] = {
	K("Tab", 0, KEY_TAB, 1.5), K("q", "Q", KEY_Q, 1), K("w", "W", KEY_W, 1),
	K("e", "E", KEY_E, 1), K("r", "R", KEY_R, 1), K("t", "T", KEY_T, 1),
	K("y", "Y", KEY_Y, 1), K("u", "U", KEY_U, 1), K("i", "I", KEY_I, 1),
	K("o", "O", KEY_O, 1), K("p", "P", KEY_P, 1), K("[", "{", KEY_LEFTBRACE, 1),
	K("]", "}", KEY_RIGHTBRACE, 1), K("\\", "|", KEY_BACKSLASH, 1.5), END
};
static struct key row3[] = {
	MOD("Ctrl", KEY_LEFTCTRL, 1.75, M_CTRL), K("a", "A", KEY_A, 1),
	K("s", "S", KEY_S, 1), K("d", "D", KEY_D, 1), K("f", "F", KEY_F, 1),
	K("g", "G", KEY_G, 1), K("h", "H", KEY_H, 1), K("j", "J", KEY_J, 1),
	K("k", "K", KEY_K, 1), K("l", "L", KEY_L, 1), K(";", ":", KEY_SEMICOLON, 1),
	K("'", "\"", KEY_APOSTROPHE, 1), K("Enter", 0, KEY_ENTER, 2.25), END
};
static struct key row4[] = {
	MOD("Shift", KEY_LEFTSHIFT, 2, M_SHIFT), K("z", "Z", KEY_Z, 1),
	K("x", "X", KEY_X, 1), K("c", "C", KEY_C, 1), K("v", "V", KEY_V, 1),
	K("b", "B", KEY_B, 1), K("n", "N", KEY_N, 1), K("m", "M", KEY_M, 1),
	K(",", "<", KEY_COMMA, 1), K(".", ">", KEY_DOT, 1), K("/", "?", KEY_SLASH, 1),
	K("Ins", 0, KEY_INSERT, 1), K("\x18", 0, KEY_UP, 1), K("PgU", 0, KEY_PAGEUP, 1),
	END
};
static struct key row5[] = {
	MOD("Alt", KEY_LEFTALT, 1.5, M_ALT), K("Home", 0, KEY_HOME, 1.5),
	K("End", 0, KEY_END, 1.5), K("", 0, KEY_SPACE, 6.5),
	K("PgD", 0, KEY_PAGEDOWN, 1), K("\x1b", 0, KEY_LEFT, 1),
	K("\x19", 0, KEY_DOWN, 1), K("\x1a", 0, KEY_RIGHT, 1), END
};
static struct key *rows[NROWS] = { row0, row1, row2, row3, row4, row5 };

/* colours, RGB565 */
#define C_BG	0x0000
#define C_KEY	0x31a6
#define C_SPEC	0x2124
#define C_FKEY	0x1929
#define C_TEXT	0xffff
#define C_DOWN	0x04df
#define C_LATCH	0xfe60
#define C_LOCK	0xfb00

static uint16_t *fbmem;
static int fb_fd = -1, ui_fd = -1, dryrun;
static unsigned fb_pages = 1, fb_page, line_px = W;
static struct fb_var_screeninfo var;

static int latched, locked;	/* modifier masks */
static struct key *down_key;

static void layout(void)
{
	for (int r = 0; r < NROWS; r++) {
		float u = 0;
		for (struct key *k = rows[r]; k->lbl; k++) {
			int x0 = (int)(u * W / UNITS + 0.5f);
			u += k->w;
			int x1 = (int)(u * W / UNITS + 0.5f);
			k->x = x0;
			k->kw = x1 - x0;
			k->y = r * ROW_H;
		}
	}
}

static uint16_t *page_ptr(unsigned p)
{
	return fbmem + (size_t)p * H * line_px;
}

static void fill(uint16_t *pg, int x, int y, int w, int h, uint16_t c)
{
	for (int j = y; j < y + h; j++)
		for (int i = x; i < x + w; i++)
			pg[j * line_px + i] = c;
}

static void text(uint16_t *pg, int cx, int cy, int maxw, const char *s, uint16_t c)
{
	int n = strlen(s);
	if (!n)
		return;
	int adv = 8;
	if (n * adv > maxw)
		adv = maxw / n < 6 ? 6 : maxw / n;	/* squeeze long labels */
	int x = cx - (n * adv) / 2;
	int y = cy - 4;
	for (; *s; s++, x += adv) {
		const unsigned char *g = font8x8[(unsigned char)*s];
		for (int j = 0; j < 8; j++)
			for (int i = 0; i < 8; i++)
				if (g[j] & (0x80 >> i)) {
					int px = x + i, py = y + j;
					if (px >= 0 && px < W && py >= 0 && py < H)
						pg[py * line_px + px] = c;
				}
	}
}

static void draw(void)
{
	unsigned target = fb_pages > 1 ? fb_page ^ 1 : 0;
	uint16_t *pg = page_ptr(target);
	int shift = (latched | locked) & M_SHIFT;

	fill(pg, 0, 0, W, H, C_BG);
	for (int r = 0; r < NROWS; r++)
		for (struct key *k = rows[r]; k->lbl; k++) {
			uint16_t c = r == 0 ? C_FKEY : (k->slbl || k->code == KEY_SPACE ? C_KEY : C_SPEC);
			if (k->mod & locked)
				c = C_LOCK;
			else if (k->mod & latched)
				c = C_LATCH;
			if (k == down_key)
				c = C_DOWN;
			fill(pg, k->x + 1, k->y + 1, k->kw - 2, ROW_H - 2, c);
			const char *l = shift && k->slbl ? k->slbl : k->lbl;
			uint16_t tc = (c == C_LATCH || c == C_LOCK) ? 0x0000 : C_TEXT;
			text(pg, k->x + k->kw / 2, k->y + ROW_H / 2, k->kw - 3, l, tc);
		}

	if (fb_fd >= 0) {
		var.yoffset = target * H;
		/* ctr-lcd only copies to the panel on pan; also needed with one page */
		if (ioctl(fb_fd, FBIOPAN_DISPLAY, &var) < 0)
			ioctl(fb_fd, FBIOPUT_VSCREENINFO, &var);
	} else {
		fprintf(stderr, "pan %u\n", target);
		msync(fbmem, (size_t)fb_pages * H * line_px * 2, MS_SYNC);
	}
	fb_page = target;
}

static void emit(int type, int code, int value)
{
	struct ev16 e = { 0, 0, type, code, value };
	if (dryrun) {
		if (type == EV_KEY)
			printf("key %d %s\n", code, value ? "down" : "up");
		return;
	}
	if (write(ui_fd, &e, sizeof(e)) != sizeof(e))
		perror("osk: uinput write");
}

static void mods(int mask, int value)
{
	if (mask & M_CTRL)
		emit(EV_KEY, KEY_LEFTCTRL, value);
	if (mask & M_ALT)
		emit(EV_KEY, KEY_LEFTALT, value);
	if (mask & M_SHIFT)
		emit(EV_KEY, KEY_LEFTSHIFT, value);
}

static struct key *hit(int x, int y)
{
	int r = y / ROW_H;
	if (r < 0 || r >= NROWS)
		return NULL;
	for (struct key *k = rows[r]; k->lbl; k++)
		if (x >= k->x && x < k->x + k->kw)
			return k;
	return NULL;
}

static void touch_down(int x, int y)
{
	struct key *k = hit(x, y);
	if (!k)
		return;
	if (k->mod) {
		if (locked & k->mod)
			locked &= ~k->mod;
		else if (latched & k->mod) {
			latched &= ~k->mod;
			locked |= k->mod;
		} else
			latched |= k->mod;
		draw();
		return;
	}
	down_key = k;
	mods(latched | locked, 1);
	emit(EV_KEY, k->code, 1);
	emit(EV_SYN, SYN_REPORT, 0);
	draw();
}

static void touch_up(void)
{
	if (!down_key)
		return;
	emit(EV_KEY, down_key->code, 0);
	mods(latched | locked, 0);
	emit(EV_SYN, SYN_REPORT, 0);
	down_key = NULL;
	latched = 0;
	draw();
}

static int open_fb(void)
{
	const char *f = getenv("OSK_FB");
	if (f) {
		size_t len = (size_t)W * H * 2 * 2;
		int fd = open(f, O_RDWR | O_CREAT, 0644);
		if (fd < 0 || ftruncate(fd, len) < 0)
			return -1;
		fbmem = mmap(NULL, len, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
		fb_pages = 2;
		return fbmem == MAP_FAILED ? -1 : 0;
	}

	for (int i = 0; i < 8; i++) {
		char p[32];
		struct fb_fix_screeninfo fix;
		snprintf(p, sizeof(p), "/dev/fb%d", i);
		int fd = open(p, O_RDWR);
		if (fd < 0)
			continue;
		if (ioctl(fd, FBIOGET_FSCREENINFO, &fix) == 0 && !strcmp(fix.id, "ctr-lcd") &&
		    ioctl(fd, FBIOGET_VSCREENINFO, &var) == 0) {
			if (var.xres != W || var.yres != H || var.bits_per_pixel != 16) {
				fprintf(stderr, "osk: unexpected mode %ux%u@%u\n",
					var.xres, var.yres, var.bits_per_pixel);
				close(fd);
				return -1;
			}
			line_px = fix.line_length / 2;
			fb_pages = var.yres_virtual >= 2 * H ? 2 : 1;
			fbmem = mmap(NULL, fix.smem_len, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
			if (fbmem == MAP_FAILED) {
				perror("osk: mmap");
				close(fd);
				return -1;
			}
			fb_fd = fd;
			fb_page = var.yoffset / H;
			fprintf(stderr, "osk: using %s (%u page%s)\n", p, fb_pages, fb_pages > 1 ? "s" : "");
			return 0;
		}
		close(fd);
	}
	fprintf(stderr, "osk: bottom screen framebuffer (ctr-lcd) not found\n");
	return -1;
}

static int open_touch(void)
{
	const char *f = getenv("OSK_TOUCH");
	if (f)
		return open(f, O_RDONLY);

	for (int i = 0; i < 32; i++) {
		char p[32], name[128] = "";
		unsigned long abs = 0;
		snprintf(p, sizeof(p), "/dev/input/event%d", i);
		int fd = open(p, O_RDONLY);
		if (fd < 0)
			continue;
		ioctl(fd, EVIOCGNAME(sizeof(name)), name);
		ioctl(fd, EVIOCGBIT(EV_ABS, sizeof(abs)), &abs);
		if ((abs & (1UL << ABS_X)) && (abs & (1UL << ABS_Y)) && strstr(name, "ouch")) {
			fprintf(stderr, "osk: using %s (%s)\n", p, name);
			return fd;
		}
		close(fd);
	}
	fprintf(stderr, "osk: touchscreen not found\n");
	return -1;
}

static int open_uinput(void)
{
	int fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK);
	if (fd < 0) {
		perror("osk: /dev/uinput");
		return -1;
	}
	ioctl(fd, UI_SET_EVBIT, EV_KEY);
	ioctl(fd, UI_SET_EVBIT, EV_SYN);
	ioctl(fd, UI_SET_EVBIT, EV_REP);	/* kernel autorepeat while held */
	for (int r = 0; r < NROWS; r++)
		for (struct key *k = rows[r]; k->lbl; k++)
			ioctl(fd, UI_SET_KEYBIT, k->code);

	struct uinput_setup us;
	memset(&us, 0, sizeof(us));
	us.id.bustype = BUS_VIRTUAL;
	us.id.vendor = 0x3d5;
	us.id.product = 0x0001;
	strcpy(us.name, "3DS on-screen keyboard");
	if (ioctl(fd, UI_DEV_SETUP, &us) < 0 || ioctl(fd, UI_DEV_CREATE) < 0) {
		perror("osk: uinput setup");
		close(fd);
		return -1;
	}
	return fd;
}

static void quit(int sig)
{
	(void)sig;
	if (ui_fd >= 0)
		ioctl(ui_fd, UI_DEV_DESTROY);
	_exit(0);
}

int main(void)
{
	int tfd, x = 0, y = 0, touch = 0, was_touch = 0;
	struct ev16 e;

	dryrun = getenv("OSK_DRYRUN") != NULL;
	if (dryrun)
		setvbuf(stdout, NULL, _IOLBF, 0);
	layout();
	if (open_fb() < 0)
		return 1;
	if ((tfd = open_touch()) < 0)
		return 1;
	if (!dryrun && (ui_fd = open_uinput()) < 0)
		return 1;
	signal(SIGTERM, quit);
	signal(SIGINT, quit);
	draw();

	for (;;) {
		ssize_t n = read(tfd, &e, sizeof(e));
		if (n != sizeof(e)) {
			if (n < 0 && errno == EINTR)
				continue;
			break;
		}
		if (e.type == EV_ABS && e.code == ABS_X)
			x = e.value;
		else if (e.type == EV_ABS && e.code == ABS_Y)
			y = e.value;
		else if (e.type == EV_KEY && e.code == BTN_TOUCH)
			touch = e.value;
		else if (e.type == EV_SYN && e.code == SYN_REPORT) {
			if (touch && !was_touch)
				touch_down(x, y);
			else if (!touch && was_touch)
				touch_up();
			was_touch = touch;
		}
	}
	quit(0);
	return 0;
}

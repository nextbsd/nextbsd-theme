/*
 * AppearanceMetrics.h
 *
 * The sizes NextBSD's controls, windows and standard panels are drawn and
 * laid out with (nextbsd/nextbsd#871).
 *
 * The names and values are those of the Gershwin desktop's Eau theme
 * (gershwin-desktop/gershwin-eau-theme, AppearanceMetrics.h), so that an
 * app laid out for one desktop fits the other: a window made for 18-point
 * checkboxes, 22-point text fields and 20-point buttons at least 100 wide
 * looks the same on both. Only the numbers are shared; the drawing is this
 * theme's own.
 *
 * Use these wherever a layout is made in code, in this theme and in apps,
 * and add a constant here before hardcoding a new number.
 *
 * All values are points; the window server scales them on HiDPI screens.
 */

#ifndef NB_APPEARANCE_METRICS_H
#define NB_APPEARANCE_METRICS_H

#import <AppKit/AppKit.h>

/* Windows: the title bar, and the smallest alert or dialog. */
static const float METRICS_TITLEBAR_HEIGHT = 22.0;
static const float METRICS_WIN_MIN_WIDTH = 500.0;
static const float METRICS_WIN_MIN_HEIGHT = 100.0;
/* An alert taller than this scrolls its message. */
static const float METRICS_WIN_MAX_HEIGHT = 350.0;
/* An alert is never wider than this share of the screen, nor taller than
   the second. */
static const float METRICS_SIZE_SCALE = 0.6;
static const float METRICS_SIZE_SCALE_HEIGHT = 0.36;

/* Content keeps this far from the window's edges. */
static const float METRICS_CONTENT_TOP_MARGIN = 15.0;
static const float METRICS_CONTENT_SIDE_MARGIN = 24.0;
static const float METRICS_CONTENT_BOTTOM_MARGIN = 20.0;

/* Alerts and dialogs: a 64-point icon 24 from the left and the top; the
   title and message start 104 from the left (24 + 64 + 16), 8 apart. */
static const float METRICS_ICON_SIDE = 64.0;
static const float METRICS_ICON_LEFT = 24.0;
static const float METRICS_ICON_TOP = 24.0;
static const float METRICS_TEXT_LEFT = 104.0;
static const float METRICS_TITLE_MESSAGE_GAP = 8.0;

/* Push buttons: 20 high (a button asked for at 19 to 24 is drawn 20
   high), small ones 17 (14 to 18); at least 100 wide; 12 between two. */
static const float METRICS_BUTTON_HEIGHT = 20.0;
static const float METRICS_BUTTON_SMALL_HEIGHT = 17.0;
static const float METRICS_BUTTON_MIN_WIDTH = 100.0;
static const float METRICS_BUTTON_HORIZ_INTERSPACE = 12.0;
static const float METRICS_BUTTON_VERT_INTERSPACE = 12.0;

/* Checkboxes and radio buttons: 18 square, their lines 20 apart baseline
   to baseline; small ones 14, 18 apart. */
static const float METRICS_RADIO_BUTTON_SIZE = 18.0;
static const float METRICS_RADIO_BUTTON_LINE_SPACING = 20.0;
static const float METRICS_RADIO_BUTTON_SMALL_SIZE = 14.0;
static const float METRICS_RADIO_BUTTON_SMALL_LINE_SPACING = 18.0;

/* Text fields, and the pop-up buttons beside them. */
static const float METRICS_TEXT_INPUT_FIELD_HEIGHT = 22.0;
static const float METRICS_TEXT_INPUT_SELECTION_HEIGHT = 16.0;

/* Tabs. */
static const float METRICS_TAB_HEIGHT = 30.0;
static const float METRICS_TAB_SMALL_HEIGHT = 25.0;

/* Scroll bars. */
#define METRICS_SCROLLBAR_WIDTH 11.0

/*
 * Spacing, always a multiple of 2:
 *   8   a control and its label or icon
 *  12   two buttons or fields side by side; a tab view and the window's top
 *  16   two controls one above the other; a box's edge and what's in it
 *  20   the window's bottom edge and the controls; two groups of controls
 *  24   the window's sides and the controls
 */
static const float METRICS_SPACE_8 = 8.0;
static const float METRICS_SPACE_12 = 12.0;
static const float METRICS_SPACE_16 = 16.0;
static const float METRICS_SPACE_20 = 20.0;
static const float METRICS_SPACE_24 = 24.0;

/* Fonts: 13 for text and controls, 11 for small print, 10 for labels on
   sliders and icon buttons. */
#define METRICS_FONT_SYSTEM_REGULAR_13 ([NSFont systemFontOfSize: 13])
#define METRICS_FONT_SYSTEM_BOLD_13 ([NSFont boldSystemFontOfSize: 13])
#define METRICS_FONT_SYSTEM_REGULAR_11 ([NSFont systemFontOfSize: 11])
#define METRICS_FONT_SYSTEM_BOLD_11 ([NSFont boldSystemFontOfSize: 11])
#define METRICS_FONT_APPLICATION_13 ([NSFont systemFontOfSize: 13])
#define METRICS_FONT_LABEL_10 ([NSFont systemFontOfSize: 10])

#endif /* NB_APPEARANCE_METRICS_H */

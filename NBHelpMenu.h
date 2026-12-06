/*
 * NBHelpMenu.h: every app's Help menu, as on macOS.
 *
 * Copyright (c) 2026, Joseph Maloney
 * SPDX-License-Identifier: BSD-2-Clause
 */

#ifndef NB_HELP_MENU_H
#define NB_HELP_MENU_H

#import <AppKit/AppKit.h>

@interface NBHelpMenu : NSObject
/* Makes the main menu's Help menu the search field, the app's help,
   NextBSD Help and Keyboard Shortcuts, and nothing else (making the
   menu if the app has none). The app's own Help items go. Safe to call
   again. */
+ (void) organizeMainMenu: (NSMenu *)menu horizontal: (BOOL)horizontal;
/* Draws the search item as a field; NO for any other item. */
+ (BOOL) drawItemCell: (NSMenuItemCell *)cell
            withFrame: (NSRect)frame
          highlighted: (BOOL)highlighted
                field: (NSColor *)field
               border: (NSColor *)border;
@end

#endif

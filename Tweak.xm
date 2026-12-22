#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <substrate.h>
#import <version.h>
#import "STIPrivate.h"

// SwapTheIsland: on the Dynamic Island, the Now Playing (music) and Timer elements get their gestures swapped.
//   tap  -> expand (what hold does by default)
//   hold -> open the app (what tap does by default)
// Every other element (calls, maps, Live Activities...) keeps its stock gestures.
//
// SBSystemApertureViewController receives one container action per gesture:
//   tap  -> SBSAContainerTapAction   -> _handleContainerTapAction:   (hands the tap to the element, which launches the app)
//   hold -> SBSAContainerPressAction -> _handleContainerPressAction: (expands the element)
// Both handlers are also called with nil (no-ops) many times, so only a real action is swapped.
// To swap, the action is rebuilt as the other kind (same UUID) and sent to the other handler.

#ifdef STI_DEBUG
#include <roothide.h>

static void STILogWrite(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
static void STILogWrite(NSString *format, ...) {
	static dispatch_queue_t queue;
	static NSDateFormatter *formatter;
	static NSString *path;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		queue = dispatch_queue_create("com.qn.swaptheisland.log", DISPATCH_QUEUE_SERIAL);
		formatter = [NSDateFormatter new];
		formatter.dateFormat = @"MM-dd HH:mm:ss.SSS";
		path = jbroot(@"/var/mobile/Library/Caches/SwapTheIsland.log");
	});
	va_list args;
	va_start(args, format);
	NSString *text = [[NSString alloc] initWithFormat:format arguments:args];
	va_end(args);
	NSLog(@"[SwapTheIsland] %@", text);
	NSData *line = [[NSString stringWithFormat:@"%@ %@\n", [formatter stringFromDate:[NSDate date]], text] dataUsingEncoding:NSUTF8StringEncoding];
	dispatch_async(queue, ^{
		NSFileHandle *file = [NSFileHandle fileHandleForWritingAtPath:path];
		if (!file) {
			[line writeToFile:path atomically:NO];
			return;
		}
		[file seekToEndOfFile];
		[file writeData:line];
		[file closeFile];
	});
}

#define STILog(fmt, ...) STILogWrite(fmt, ##__VA_ARGS__)
#else
#define STILog(...) ((void)0)
#endif

// Elements whose gestures are swapped: Now Playing (music) and Timer.
static NSSet<NSString *> *STISwappedElementIdentifiers(void) {
	static NSSet<NSString *> *identifiers;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		identifiers = [NSSet setWithObjects:@"systemApertureElementIdentifierNowPlaying", @"systemApertureElementIdentifierTimer", nil];
	});
	return identifiers;
}

static NSString *const kTapReason = @"containerPressBehaviorProvider.tapAction";
static NSString *const kPressReason = @"containerPressBehaviorProvider.pressAction";

// SALayoutMode: 1 minimal, 2 compact, 3 expanded. Only swap while the element is collapsed, so
// the buttons of the expanded view and taps inside it keep working as usual.
static const long long kLayoutModeMinimal = 1;
static const long long kLayoutModeCompact = 2;

// set while a swapped action is being handled, so it is not swapped again
static BOOL gSwapping;

// where the current touch began, in window coordinates
static CGPoint gTouchPoint;
static BOOL gHasTouchPoint;

// YES when this element is one of STISwappedElementIdentifiers() and is collapsed.
static BOOL STIIsCollapsedSwappedElement(SAUIElementViewController *element) {
	// providers come in several classes (scene element, status bar pill, lock...)
	id provider = element.elementViewProvider;
	if (![provider respondsToSelector:@selector(elementIdentifier)] || ![STISwappedElementIdentifiers() containsObject:[provider elementIdentifier]])
		return NO;
	if (![provider respondsToSelector:@selector(layoutMode)])
		return NO;
	long long layoutMode = [provider layoutMode];
	return layoutMode == kLayoutModeMinimal || layoutMode == kLayoutModeCompact;
}

// YES when the touch that produced the current action was on a collapsed element from
// STISwappedElementIdentifiers().
static BOOL STITouchedCollapsedSwappedElement(UIViewController *systemApertureViewController) {
	SAUISystemApertureManager *manager = MSHookIvar<SAUISystemApertureManager *>(systemApertureViewController, "_systemApertureManager");
	NSArray *elements = manager.orderedElementViewControllers;

	for (SAUIElementViewController *element in elements) {
		if (!STIIsCollapsedSwappedElement(element))
			continue;

		// the only element on the island: the touch can only have been on it
		if (elements.count == 1)
			return YES;

		// several elements share the island: the touch has to be inside this one
		UIView *view = element.viewIfLoaded;
		if (gHasTouchPoint && view.window && CGRectContainsPoint([view convertRect:view.bounds toView:nil], gTouchPoint))
			return YES;
	}
	return NO;
}

%group Flip

%hook SBSystemApertureViewController

// The long press recognizer is reset by the time a tap action arrives (its location is then
// zero), so the touch point is taken when the touch begins. It always precedes the action.
- (void)_handleInteractionLongPress:(UILongPressGestureRecognizer *)recognizer {
	if (recognizer.state == UIGestureRecognizerStateBegan) {
		gTouchPoint = [recognizer locationInView:nil];
		gHasTouchPoint = YES;
	}
	%orig;
}

// tap: expand instead of opening the app
- (BOOL)_handleContainerTapAction:(id)action {
	if (action && !gSwapping && STITouchedCollapsedSwappedElement(self)) {
		STILog(@"tap -> expand");
		SBSAContainerPressAction *press = [[%c(SBSAContainerPressAction) alloc] initWithAssociatedInterfaceElementIdentifier:[action associatedInterfaceElementIdentifier] reasons:@[ kPressReason ]];
		gSwapping = YES;
		BOOL handled = [self _handleContainerPressAction:press];
		gSwapping = NO;
		return handled;
	}
	return %orig;
}

// hold: open the app instead of expanding
- (BOOL)_handleContainerPressAction:(id)action {
	if (action && !gSwapping && STITouchedCollapsedSwappedElement(self)) {
		STILog(@"hold -> open app");
		SBSAContainerTapAction *tap = [[%c(SBSAContainerTapAction) alloc] initWithAssociatedInterfaceElementIdentifier:[action associatedInterfaceElementIdentifier] reasons:@[ kTapReason ]];
		gSwapping = YES;
		BOOL handled = [self _handleContainerTapAction:tap];
		gSwapping = NO;
		return handled;
	}
	return %orig;
}

%end

%end

// iOS 16 has no container actions: each element view controller gets -handleTap: and
// -handleLongPress: itself (the argument is the island's long press recognizer), so the swap is
// just calling the other handler on self. Tested on iOS 16.3.1 (Now Playing and Timer).
static NSString *STIElementIdentifier16(id provider) {
	if (![provider respondsToSelector:@selector(element)])
		return nil;
	id element = [provider element];
	return [element respondsToSelector:@selector(elementIdentifier)] ? [element elementIdentifier] : nil;
}

static BOOL STIIsCollapsedSwappedElement16(SAUIElementViewController *controller) {
	NSString *identifier = STIElementIdentifier16(controller.elementViewProvider);
	if (!identifier || ![STISwappedElementIdentifiers() containsObject:identifier])
		return NO;
	long long layoutMode = [controller layoutMode];
	return layoutMode == kLayoutModeMinimal || layoutMode == kLayoutModeCompact;
}

static void STILogGesture(SAUIElementViewController *element, NSString *gesture, id argument) {
#ifdef STI_DEBUG
	id provider = element.elementViewProvider;
	STILog(@"%@ on %@ (layoutMode %lld): %@", gesture,
		STIElementIdentifier16(provider) ?: NSStringFromClass([provider class]), [element layoutMode], argument);
#endif
}

%group Flip16

%hook SAUIElementViewController

// tap: expand instead of opening the app
- (BOOL)handleTap:(id)gesture {
	STILogGesture(self, @"handleTap:", gesture);
	if (!gSwapping && STIIsCollapsedSwappedElement16(self)) {
		STILog(@"tap -> expand");
		gSwapping = YES;
		BOOL handled = [self handleLongPress:gesture];
		gSwapping = NO;
		return handled;
	}
	return %orig;
}

// hold: open the app instead of expanding
- (BOOL)handleLongPress:(id)gesture {
	STILogGesture(self, @"handleLongPress:", gesture);
	if (!gSwapping && STIIsCollapsedSwappedElement16(self)) {
		STILog(@"hold -> open app");
		gSwapping = YES;
		BOOL handled = [self handleTap:gesture];
		gSwapping = NO;
		return handled;
	}
	return %orig;
}

%end

%end

// The private classes below belong to SpringBoard and differ between iOS versions (the Dynamic
// Island exists since iOS 16). If anything is missing the tweak stays off and the island keeps
// its stock gestures, instead of swallowing them.
%ctor {
	Class viewController = %c(SBSystemApertureViewController);
	Class tapAction = %c(SBSAContainerTapAction);
	Class pressAction = %c(SBSAContainerPressAction);
	SEL actionInitializer = @selector(initWithAssociatedInterfaceElementIdentifier:reasons:);
	SEL actionIdentifier = @selector(associatedInterfaceElementIdentifier);
	BOOL supported = viewController
		&& [tapAction instancesRespondToSelector:actionInitializer]
		&& [tapAction instancesRespondToSelector:actionIdentifier]
		&& [pressAction instancesRespondToSelector:actionInitializer]
		&& [pressAction instancesRespondToSelector:actionIdentifier]
		&& %c(SAUIElementViewController)
		&& class_getInstanceVariable(viewController, "_systemApertureManager")
		&& [viewController instancesRespondToSelector:@selector(_handleInteractionLongPress:)]
		&& [viewController instancesRespondToSelector:@selector(_handleContainerTapAction:)]
		&& [viewController instancesRespondToSelector:@selector(_handleContainerPressAction:)];
	if (supported) {
		STILog(@"enabled (iOS %@)", UIDevice.currentDevice.systemVersion);
		%init(Flip);
		return;
	}
	// iOS 17+ also has handleTap:/handleLongPress:, so without the version check a changed
	// SpringBoard API there would fall through to the iOS 16 hooks.
	Class elementController = %c(SAUIElementViewController);
	BOOL supported16 = !IS_IOS_OR_NEWER(iOS_17_0)
		&& [elementController instancesRespondToSelector:@selector(elementViewProvider)]
		&& [elementController instancesRespondToSelector:@selector(layoutMode)]
		&& [elementController instancesRespondToSelector:@selector(handleTap:)]
		&& [elementController instancesRespondToSelector:@selector(handleLongPress:)];
	STILog(@"%@ (iOS %@)", supported16 ? @"enabled (iOS 16 element handlers)" : @"disabled: private API not found", UIDevice.currentDevice.systemVersion);
	if (supported16)
		%init(Flip16);
}

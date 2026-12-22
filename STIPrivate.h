#import <UIKit/UIKit.h>

// Private interfaces used by the iOS 16 and iOS 17 gesture handlers.

// SpringBoard.framework
@interface SBSAContainerTapAction : NSObject
- (instancetype)initWithAssociatedInterfaceElementIdentifier:(NSUUID *)identifier reasons:(NSArray *)reasons;
- (NSUUID *)associatedInterfaceElementIdentifier;
@end

@interface SBSAContainerPressAction : NSObject
- (instancetype)initWithAssociatedInterfaceElementIdentifier:(NSUUID *)identifier reasons:(NSArray *)reasons;
- (NSUUID *)associatedInterfaceElementIdentifier;
@end

@interface SBSystemApertureViewController : UIViewController
- (BOOL)_handleContainerTapAction:(id)action;
- (BOOL)_handleContainerPressAction:(id)action;
@end

// SystemApertureUI.framework
@interface SAUISystemApertureManager : NSObject
@property (nonatomic, readonly, copy) NSArray *orderedElementViewControllers;
@end

// Wraps each element on the island and exposes its view provider.
@interface SAUIElementViewController : UIViewController
@property (nonatomic, readonly) id elementViewProvider;
// iOS 16 (from the iOS 16.3 headers): each element gets its own gestures.
// layoutMode and handleLongPress: are inherited from SAUILayoutSpecifyingElementViewController.
- (long long)layoutMode;
- (BOOL)handleTap:(id)gesture;
- (BOOL)handleLongPress:(id)gesture;
@end

// Providers and elements come in several classes. Guard these messages with respondsToSelector:.
@interface NSObject (STIPrivate)
- (id)element;
- (NSString *)elementIdentifier;
- (long long)layoutMode;
@end

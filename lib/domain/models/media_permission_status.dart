/// Domain representation of media library permission states.
enum MediaPermissionStatus {
  /// Permission has not yet been requested from the user.
  notRequested,

  /// User denied permission, but the OS may still allow another request.
  denied,

  /// Permission was permanently denied; user must enable it in device settings.
  permanentlyDenied,

  /// User granted full access to the photo library.
  fullAccess,

  /// User granted access only to selected photos/screenshots.
  limitedAccess,

  /// Photo library access is restricted by OS policy or unavailable.
  restricted;

  bool get hasAccess =>
      this == MediaPermissionStatus.fullAccess ||
      this == MediaPermissionStatus.limitedAccess;

  bool get isLimited => this == MediaPermissionStatus.limitedAccess;

  bool get isPermanentlyDenied =>
      this == MediaPermissionStatus.permanentlyDenied;
}

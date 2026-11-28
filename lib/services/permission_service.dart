import 'dart:io';

import 'package:photo_manager/photo_manager.dart';

import '../domain/models/media_permission_status.dart';

abstract class IPermissionService {
  Future<PermissionState> requestPermissions();
  Future<PermissionState> getPermissionState();
  Future<void> presentLimitedPicker();
  bool isAuthorized(PermissionState state);
  bool isLimited(PermissionState state);
}

/// Domain-facing permission contract that exposes all 6 permission states
/// without leaking `photo_manager` types to the UI.
abstract class IMediaPermissionService {
  Future<MediaPermissionStatus> checkStatus();
  Future<MediaPermissionStatus> requestAccess();
  Future<void> presentLimitedSelection();
  Future<void> openAppSettings();
}

class PhotoManagerPermissionService
    implements IPermissionService, IMediaPermissionService {
  static const PermissionRequestOption _requestOption = PermissionRequestOption(
    iosAccessLevel: IosAccessLevel.readWrite,
    androidPermission: AndroidPermission(
      type: RequestType.image,
      mediaLocation: false,
    ),
  );

  bool _hasRequestedInSession = false;

  @override
  Future<PermissionState> requestPermissions() async {
    _hasRequestedInSession = true;
    return PhotoManager.requestPermissionExtend(requestOption: _requestOption);
  }

  @override
  Future<PermissionState> getPermissionState() async {
    return PhotoManager.getPermissionState(requestOption: _requestOption);
  }

  @override
  Future<void> presentLimitedPicker() async {
    await PhotoManager.presentLimited(type: RequestType.image);
  }

  @override
  bool isAuthorized(PermissionState state) {
    return state.isAuth && state != PermissionState.limited;
  }

  @override
  bool isLimited(PermissionState state) {
    return state == PermissionState.limited;
  }

  @override
  Future<MediaPermissionStatus> checkStatus() async {
    final state = await getPermissionState();
    return _mapState(state, fromRequest: false);
  }

  @override
  Future<MediaPermissionStatus> requestAccess() async {
    final state = await requestPermissions();
    return _mapState(state, fromRequest: true);
  }

  @override
  Future<void> presentLimitedSelection() => presentLimitedPicker();

  @override
  Future<void> openAppSettings() => PhotoManager.openSetting();

  MediaPermissionStatus _mapState(
    PermissionState state, {
    required bool fromRequest,
  }) {
    switch (state) {
      case PermissionState.notDetermined:
        return MediaPermissionStatus.notRequested;
      case PermissionState.authorized:
        return MediaPermissionStatus.fullAccess;
      case PermissionState.limited:
        return MediaPermissionStatus.limitedAccess;
      case PermissionState.restricted:
        return MediaPermissionStatus.restricted;
      case PermissionState.denied:
        // On iOS, once denied, the system prompt will not be shown again.
        if (Platform.isIOS || Platform.isMacOS) {
          return MediaPermissionStatus.permanentlyDenied;
        }
        // On Android, if we already requested and it remains denied, treat as
        // permanently denied so the UI offers Settings rather than looping.
        if (!fromRequest && _hasRequestedInSession) {
          return MediaPermissionStatus.permanentlyDenied;
        }
        return MediaPermissionStatus.denied;
    }
  }
}

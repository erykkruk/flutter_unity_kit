import 'package:flutter/widgets.dart';

import '../bridge/bridge.dart';
import '../exceptions/exceptions.dart';
import '../utils/logger.dart';

/// Mixin that automatically pauses/resumes Unity when the app
/// goes to background/foreground.
///
/// Apply both [WidgetsBindingObserver] and [UnityLifecycleMixin] to your
/// [State] class so that app lifecycle events are forwarded to the bridge.
///
/// App lifecycle events do not always line up with the bridge state: the
/// app can go to the background before Unity reports ready, come back
/// `resumed` from `inactive` (notification shade, system dialogs) without
/// ever being `paused`, or outlive a disposed bridge. In those cases the
/// bridge rejects the transition with a [LifecycleException] or
/// [BridgeException]; the mixin logs it and skips the call instead of
/// surfacing an unhandled async error. Any other error still propagates.
///
/// Usage:
/// ```dart
/// class _MyWidgetState extends State<MyWidget>
///     with WidgetsBindingObserver, UnityLifecycleMixin {
///   late final UnityBridge _bridge;
///
///   @override
///   UnityBridge get bridge => _bridge;
///
///   @override
///   void initState() {
///     super.initState();
///     _bridge = UnityBridgeImpl(platform: UnityKitPlatform.instance);
///     initLifecycle(); // Must call to register observer
///   }
///
///   @override
///   void dispose() {
///     disposeLifecycle(); // Must call to unregister observer
///     super.dispose();
///   }
/// }
/// ```
mixin UnityLifecycleMixin<T extends StatefulWidget>
    on State<T>, WidgetsBindingObserver {
  /// Override this to provide the bridge instance.
  UnityBridge get bridge;

  /// Call in initState() to register the lifecycle observer.
  void initLifecycle() {
    WidgetsBinding.instance.addObserver(this);
  }

  /// Call in dispose() to unregister the lifecycle observer.
  void disposeLifecycle() {
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _forward('pause', bridge.pause);
    } else if (state == AppLifecycleState.resumed) {
      _forward('resume', bridge.resume);
    }
  }

  Future<void> _forward(String action, Future<void> Function() call) async {
    try {
      await call();
    } on LifecycleException catch (e) {
      _logSkipped(action, e);
    } on BridgeException catch (e) {
      _logSkipped(action, e);
    }
  }

  void _logSkipped(String action, UnityKitException error) {
    UnityKitLogger.instance.debug(
      'UnityLifecycleMixin: skipped $action, ${error.message}',
    );
  }
}

/// Lets the user cancel one in-flight upload. The data layer attaches the
/// transport-level cancellation; the domain and the screens never see dio.
class OperationCancel {
  bool _cancelled = false;
  void Function()? _hook;

  bool get isCancelled => _cancelled;

  /// Called by the transport layer with the function that aborts the request.
  void attach(void Function() hook) {
    _hook = hook;
    if (_cancelled) hook();
  }

  void cancel() {
    _cancelled = true;
    _hook?.call();
  }
}

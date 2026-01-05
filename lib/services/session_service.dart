//lib/services/session_service.dart
import 'dart:async';

class SessionService {
  Timer? _sessionTimeoutTimer;
  Timer? _sessionWarningTimer;
  Timer? _sessionDisplayTimer;
  
  final int _sessionTimeoutMinutes = 15;
  final int _warningTimeMinutes = 2;
  
  DateTime? _lastActivityTime;
  bool _isSessionWarningShown = false;
  
  Function()? onSessionWarning;
  Function()? onSessionExpired;
  Function()? onSessionExtended;

  void startSessionTimeout() {
    stopSessionTimeout();
    
    _lastActivityTime = DateTime.now();
    _isSessionWarningShown = false;
    
    _sessionDisplayTimer = Timer.periodic(Duration(seconds: 1), (timer) {
      if (_lastActivityTime == null) {
        timer.cancel();
        return;
      }
      
      DateTime now = DateTime.now();
      int elapsedSeconds = now.difference(_lastActivityTime!).inSeconds;
      int remainingSeconds = (_sessionTimeoutMinutes * 60) - elapsedSeconds;
      
      if (remainingSeconds <= 0) {
        timer.cancel();
        onSessionExpired?.call();
        return;
      }
      
      if (elapsedSeconds >= ((_sessionTimeoutMinutes - _warningTimeMinutes) * 60) &&
          !_isSessionWarningShown) {
        _isSessionWarningShown = true;
        onSessionWarning?.call();
      }
    });

    int warningSeconds = (_sessionTimeoutMinutes - _warningTimeMinutes) * 60;
    _sessionWarningTimer = Timer(Duration(seconds: warningSeconds), () {
      if (!_isSessionWarningShown) {
        _isSessionWarningShown = true;
        onSessionWarning?.call();
      }
    });

    int timeoutSeconds = _sessionTimeoutMinutes * 60;
    _sessionTimeoutTimer = Timer(Duration(seconds: timeoutSeconds), () {
      onSessionExpired?.call();
    });
  }
  
  void resetSessionTimeout() {
    _lastActivityTime = DateTime.now();
    _isSessionWarningShown = false;
    startSessionTimeout();
  }
  
  void extendSession() {
    resetSessionTimeout();
    onSessionExtended?.call();
  }
  
  void stopSessionTimeout() {
    _sessionTimeoutTimer?.cancel();
    _sessionWarningTimer?.cancel();
    _sessionDisplayTimer?.cancel();
    _lastActivityTime = null;
    _isSessionWarningShown = false;
  }
  
  void dispose() {
    stopSessionTimeout();
  }

  // Métodos para acceder al estado interno si es necesario
  DateTime? get lastActivityTime => _lastActivityTime;
  bool get isSessionWarningShown => _isSessionWarningShown;
  int get sessionTimeoutMinutes => _sessionTimeoutMinutes;
  int get warningTimeMinutes => _warningTimeMinutes;
}
import 'dart:async';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import '../models/device_state.dart';

class DeviceService {
  final StreamController<DeviceState> _stateController = StreamController<DeviceState>.broadcast();
  Stream<DeviceState> get stateStream => _stateController.stream;
  
  DeviceState _currentState = DeviceState();
  DeviceState get currentState => _currentState;

  void updateState(DeviceState newState) {
    _currentState = newState;
    if (!_stateController.isClosed) {
      _stateController.add(newState);
    }
  }

  void partialUpdate(Map<String, dynamic> updates) {
    final newState = _currentState.copyWith(
      isConnected: updates['isConnected'],
      isScanning: updates['isScanning'],
      isAutoConnecting: updates['isAutoConnecting'],
      isAuthorized: updates['isAuthorized'],
      connectionStatus: updates['connectionStatus'],
      deviceStatus: updates['deviceStatus'],
      isAuthenticating: updates['isAuthenticating'],
      authMessage: updates['authMessage'],
      currentUnixTime: updates['currentUnixTime'],
      timeSource: updates['timeSource'],
      isTimeValid: updates['isTimeValid'],
      lastTimeUpdate: updates['lastTimeUpdate'],
      isGpsValid: updates['isGpsValid'],
      gpsStatus: updates['gpsStatus'],
      lastGpsSync: updates['lastGpsSync'],
      doorStatus: updates['doorStatus'],
      alarmStatus: updates['alarmStatus'],
      isDoorOpen: updates['isDoorOpen'],
      isAlarmActive: updates['isAlarmActive'],
      isAlarmDisabled: updates['isAlarmDisabled'],
      alarmTimeRemaining: updates['alarmTimeRemaining'],
      isEmergencyModeActive: updates['isEmergencyModeActive'],
      emergencyTimeCode: updates['emergencyTimeCode'],
      currentEmergencyRelayType: updates['currentEmergencyRelayType'],
      deviceIdFromESP: updates['deviceIdFromESP'],
      isPhoneTimeSynced: updates['isPhoneTimeSynced'],
      lastPhoneTimeSync: updates['lastPhoneTimeSync'],
      isRequestingPhoneTime: updates['isRequestingPhoneTime'],
      referenceUpdateProgress: updates['referenceUpdateProgress'],
      reconnectAttempts: updates['reconnectAttempts'],
      connectedDevice: updates['connectedDevice'],
      txCharacteristic: updates['txCharacteristic'],
      rxCharacteristic: updates['rxCharacteristic'],
    );
    updateState(newState);
  }

  void startStatusUpdates() {
    _currentState.statusUpdateTimer?.cancel();
    _currentState.statusUpdateTimer = Timer.periodic(Duration(seconds: 10), (timer) {
      // El callback se maneja en MainScreen
    });
  }

  void stopStatusUpdates() {
    _currentState.statusUpdateTimer?.cancel();
  }

  void startAlarmCountdown() {
    _currentState.alarmCountdownTimer?.cancel();
    _currentState.alarmCountdownTimer = Timer.periodic(Duration(seconds: 1), (timer) {
      // El callback se maneja en MainScreen
    });
  }

  void stopAlarmCountdown() {
    _currentState.alarmCountdownTimer?.cancel();
  }

  void startTimeDisplay() {
    _currentState.timeDisplayTimer?.cancel();
    _currentState.timeDisplayTimer = Timer.periodic(Duration(seconds: 1), (timer) {
      // El callback se maneja en MainScreen
    });
  }

  void stopTimeDisplay() {
    _currentState.timeDisplayTimer?.cancel();
  }

  void startPhoneTimeSync() {
    _currentState.phoneTimeSyncTimer?.cancel();
    _currentState.phoneTimeSyncTimer = Timer.periodic(Duration(minutes: 5), (timer) {
      // El callback se maneja en MainScreen
    });
  }

  void stopPhoneTimeSync() {
    _currentState.phoneTimeSyncTimer?.cancel();
  }

  void dispose() {
    _currentState.statusUpdateTimer?.cancel();
    _currentState.alarmCountdownTimer?.cancel();
    _currentState.timeDisplayTimer?.cancel();
    _currentState.phoneTimeSyncTimer?.cancel();
    _currentState.heartbeatTimer?.cancel();
    _currentState.reconnectTimer?.cancel();
    _currentState.scanTimer?.cancel();
    _currentState.sessionTimeoutTimer?.cancel();
    _currentState.sessionWarningTimer?.cancel();
    _currentState.sessionDisplayTimer?.cancel();
    _currentState.referenceUpdateTimer?.cancel();
    _currentState.emergencyTimeTimer?.cancel();
    _currentState.dialogDebounceTimer?.cancel();
    _currentState.dialogCleanupTimer?.cancel();
    _stateController.close();
  }
}
import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

class DeviceState {
  // Estado de conexión Bluetooth
  BluetoothDevice? connectedDevice;
  BluetoothCharacteristic? txCharacteristic;
  BluetoothCharacteristic? rxCharacteristic;
  bool isConnected;
  bool isScanning;
  bool isAutoConnecting;
  bool isAuthorized;
  String connectionStatus;
  String deviceStatus;
  
  // Estado de autenticación
  bool isAuthenticating;
  String authMessage;
  Timer? referenceUpdateTimer;
  int referenceUpdateProgress;
  
  // Diálogos
  bool isDialogOpen;
  String currentDialogType;
  Set<String> activeDialogs;
  
  // Estado de tiempo UNIX
  String currentUnixTime;
  String timeSource;
  bool isTimeValid;
  DateTime? lastTimeUpdate;
  
  // Estado de GPS
  bool isGpsValid;
  String gpsStatus;
  int lastGpsSync;
  bool isBackupDoorActive;
  
  // Estado de puerta y alarma
  String doorStatus;
  String alarmStatus;
  bool isDoorOpen;
  bool isAlarmActive;
  bool isAlarmDisabled;
  int alarmTimeRemaining;
  bool isDisablingAlarm;
  
  // Estado de sesión
  Timer? sessionTimeoutTimer;
  Timer? sessionWarningTimer;
  Timer? sessionDisplayTimer;
  DateTime? lastActivityTime;
  bool isSessionWarningShown;
  int sessionTimeoutMinutes;
  int warningTimeMinutes;
  
  // Estado de emergencia
  bool isEmergencyModeActive;
  String emergencyTimeCode;
  String emergencyUnixCode;
  bool isShowingEmergencyCode;
  String currentEmergencyRelayType;
  
  // Estado TOTP
  String totpCode;
  bool isGeneratingTOTP;
  String deviceIdFromESP;
  
  // Sincronización de tiempo
  bool isPhoneTimeSynced;
  DateTime? lastPhoneTimeSync;
  bool isRequestingPhoneTime;

  // Timers
  Timer? timeDisplayTimer;
  Timer? statusUpdateTimer;
  Timer? heartbeatTimer;
  Timer? reconnectTimer;
  Timer? scanTimer;
  Timer? alarmCountdownTimer;
  Timer? dialogDebounceTimer;
  Timer? dialogCleanupTimer;
  Timer? phoneTimeSyncTimer;
  Timer? emergencyTimeTimer;

  // Contadores
  int reconnectAttempts;
  int maxReconnectAttempts;

  DeviceState({
    this.connectedDevice,
    this.txCharacteristic,
    this.rxCharacteristic,
    this.isConnected = false,
    this.isScanning = false,
    this.isAutoConnecting = false,
    this.isAuthorized = false,
    this.connectionStatus = "Iniciando...",
    this.deviceStatus = "",
    this.isAuthenticating = false,
    this.authMessage = "",
    this.referenceUpdateTimer,
    this.referenceUpdateProgress = 0,
    this.isDialogOpen = false,
    this.currentDialogType = "",
    this.activeDialogs = const {},
    this.currentUnixTime = "",
    this.timeSource = "",
    this.isTimeValid = false,
    this.lastTimeUpdate,
    this.isGpsValid = false,
    this.gpsStatus = "DESCONOCIDO",
    this.lastGpsSync = 0,
    this.isBackupDoorActive = false,
    this.doorStatus = "DESCONOCIDO",
    this.alarmStatus = "DESCONOCIDO",
    this.isDoorOpen = false,
    this.isAlarmActive = false,
    this.isAlarmDisabled = false,
    this.alarmTimeRemaining = 0,
    this.isDisablingAlarm = false,
    this.sessionTimeoutTimer,
    this.sessionWarningTimer,
    this.sessionDisplayTimer,
    this.lastActivityTime,
    this.isSessionWarningShown = false,
    this.sessionTimeoutMinutes = 15,
    this.warningTimeMinutes = 2,
    this.isEmergencyModeActive = false,
    this.emergencyTimeCode = "",
    this.emergencyUnixCode = "",
    this.isShowingEmergencyCode = false,
    this.currentEmergencyRelayType = "",
    this.totpCode = "",
    this.isGeneratingTOTP = false,
    this.deviceIdFromESP = "",
    this.isPhoneTimeSynced = false,
    this.lastPhoneTimeSync,
    this.isRequestingPhoneTime = false,
    this.timeDisplayTimer,
    this.statusUpdateTimer,
    this.heartbeatTimer,
    this.reconnectTimer,
    this.scanTimer,
    this.alarmCountdownTimer,
    this.dialogDebounceTimer,
    this.dialogCleanupTimer,
    this.phoneTimeSyncTimer,
    this.emergencyTimeTimer,
    this.reconnectAttempts = 0,
    this.maxReconnectAttempts = 5,
  });

  DeviceState copyWith({
    BluetoothDevice? connectedDevice,
    BluetoothCharacteristic? txCharacteristic,
    BluetoothCharacteristic? rxCharacteristic,
    bool? isConnected,
    bool? isScanning,
    bool? isAutoConnecting,
    bool? isAuthorized,
    String? connectionStatus,
    String? deviceStatus,
    bool? isAuthenticating,
    String? authMessage,
    Timer? referenceUpdateTimer,
    int? referenceUpdateProgress,
    bool? isDialogOpen,
    String? currentDialogType,
    Set<String>? activeDialogs,
    String? currentUnixTime,
    String? timeSource,
    bool? isTimeValid,
    DateTime? lastTimeUpdate,
    bool? isGpsValid,
    String? gpsStatus,
    int? lastGpsSync,
    bool? isBackupDoorActive,
    String? doorStatus,
    String? alarmStatus,
    bool? isDoorOpen,
    bool? isAlarmActive,
    bool? isAlarmDisabled,
    int? alarmTimeRemaining,
    bool? isDisablingAlarm,
    Timer? sessionTimeoutTimer,
    Timer? sessionWarningTimer,
    Timer? sessionDisplayTimer,
    DateTime? lastActivityTime,
    bool? isSessionWarningShown,
    int? sessionTimeoutMinutes,
    int? warningTimeMinutes,
    bool? isEmergencyModeActive,
    String? emergencyTimeCode,
    String? emergencyUnixCode,
    bool? isShowingEmergencyCode,
    String? currentEmergencyRelayType,
    String? totpCode,
    bool? isGeneratingTOTP,
    String? deviceIdFromESP,
    bool? isPhoneTimeSynced,
    DateTime? lastPhoneTimeSync,
    bool? isRequestingPhoneTime,
    Timer? timeDisplayTimer,
    Timer? statusUpdateTimer,
    Timer? heartbeatTimer,
    Timer? reconnectTimer,
    Timer? scanTimer,
    Timer? alarmCountdownTimer,
    Timer? dialogDebounceTimer,
    Timer? dialogCleanupTimer,
    Timer? phoneTimeSyncTimer,
    Timer? emergencyTimeTimer,
    int? reconnectAttempts,
    int? maxReconnectAttempts,
  }) {
    return DeviceState(
      connectedDevice: connectedDevice ?? this.connectedDevice,
      txCharacteristic: txCharacteristic ?? this.txCharacteristic,
      rxCharacteristic: rxCharacteristic ?? this.rxCharacteristic,
      isConnected: isConnected ?? this.isConnected,
      isScanning: isScanning ?? this.isScanning,
      isAutoConnecting: isAutoConnecting ?? this.isAutoConnecting,
      isAuthorized: isAuthorized ?? this.isAuthorized,
      connectionStatus: connectionStatus ?? this.connectionStatus,
      deviceStatus: deviceStatus ?? this.deviceStatus,
      isAuthenticating: isAuthenticating ?? this.isAuthenticating,
      authMessage: authMessage ?? this.authMessage,
      referenceUpdateTimer: referenceUpdateTimer ?? this.referenceUpdateTimer,
      referenceUpdateProgress: referenceUpdateProgress ?? this.referenceUpdateProgress,
      isDialogOpen: isDialogOpen ?? this.isDialogOpen,
      currentDialogType: currentDialogType ?? this.currentDialogType,
      activeDialogs: activeDialogs ?? this.activeDialogs,
      currentUnixTime: currentUnixTime ?? this.currentUnixTime,
      timeSource: timeSource ?? this.timeSource,
      isTimeValid: isTimeValid ?? this.isTimeValid,
      lastTimeUpdate: lastTimeUpdate ?? this.lastTimeUpdate,
      isGpsValid: isGpsValid ?? this.isGpsValid,
      gpsStatus: gpsStatus ?? this.gpsStatus,
      lastGpsSync: lastGpsSync ?? this.lastGpsSync,
      isBackupDoorActive: isBackupDoorActive ?? this.isBackupDoorActive,
      doorStatus: doorStatus ?? this.doorStatus,
      alarmStatus: alarmStatus ?? this.alarmStatus,
      isDoorOpen: isDoorOpen ?? this.isDoorOpen,
      isAlarmActive: isAlarmActive ?? this.isAlarmActive,
      isAlarmDisabled: isAlarmDisabled ?? this.isAlarmDisabled,
      alarmTimeRemaining: alarmTimeRemaining ?? this.alarmTimeRemaining,
      isDisablingAlarm: isDisablingAlarm ?? this.isDisablingAlarm,
      sessionTimeoutTimer: sessionTimeoutTimer ?? this.sessionTimeoutTimer,
      sessionWarningTimer: sessionWarningTimer ?? this.sessionWarningTimer,
      sessionDisplayTimer: sessionDisplayTimer ?? this.sessionDisplayTimer,
      lastActivityTime: lastActivityTime ?? this.lastActivityTime,
      isSessionWarningShown: isSessionWarningShown ?? this.isSessionWarningShown,
      sessionTimeoutMinutes: sessionTimeoutMinutes ?? this.sessionTimeoutMinutes,
      warningTimeMinutes: warningTimeMinutes ?? this.warningTimeMinutes,
      isEmergencyModeActive: isEmergencyModeActive ?? this.isEmergencyModeActive,
      emergencyTimeCode: emergencyTimeCode ?? this.emergencyTimeCode,
      emergencyUnixCode: emergencyUnixCode ?? this.emergencyUnixCode,
      isShowingEmergencyCode: isShowingEmergencyCode ?? this.isShowingEmergencyCode,
      currentEmergencyRelayType: currentEmergencyRelayType ?? this.currentEmergencyRelayType,
      totpCode: totpCode ?? this.totpCode,
      isGeneratingTOTP: isGeneratingTOTP ?? this.isGeneratingTOTP,
      deviceIdFromESP: deviceIdFromESP ?? this.deviceIdFromESP,
      isPhoneTimeSynced: isPhoneTimeSynced ?? this.isPhoneTimeSynced,
      lastPhoneTimeSync: lastPhoneTimeSync ?? this.lastPhoneTimeSync,
      isRequestingPhoneTime: isRequestingPhoneTime ?? this.isRequestingPhoneTime,
      timeDisplayTimer: timeDisplayTimer ?? this.timeDisplayTimer,
      statusUpdateTimer: statusUpdateTimer ?? this.statusUpdateTimer,
      heartbeatTimer: heartbeatTimer ?? this.heartbeatTimer,
      reconnectTimer: reconnectTimer ?? this.reconnectTimer,
      scanTimer: scanTimer ?? this.scanTimer,
      alarmCountdownTimer: alarmCountdownTimer ?? this.alarmCountdownTimer,
      dialogDebounceTimer: dialogDebounceTimer ?? this.dialogDebounceTimer,
      dialogCleanupTimer: dialogCleanupTimer ?? this.dialogCleanupTimer,
      phoneTimeSyncTimer: phoneTimeSyncTimer ?? this.phoneTimeSyncTimer,
      emergencyTimeTimer: emergencyTimeTimer ?? this.emergencyTimeTimer,
      reconnectAttempts: reconnectAttempts ?? this.reconnectAttempts,
      maxReconnectAttempts: maxReconnectAttempts ?? this.maxReconnectAttempts,
    );
  }
}
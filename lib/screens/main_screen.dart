//lib/screens/main_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:securitymantis/models/device_state.dart';
import 'package:securitymantis/models/totp_notification.dart';
import 'package:securitymantis/services/notification_service.dart';
import 'package:securitymantis/screens/login_screen.dart';
import 'package:securitymantis/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:async';
import 'dart:convert';

import '../services/bluetooth_service.dart' as my_bluetooth;
import '../services/session_service.dart';
import '../services/device_service.dart';
import '../services/command_service.dart';
import '../utils/dialog_utils.dart';
import '../utils/snackbar_utils.dart';
import '../widgets/connection_status.dart';
import '../widgets/device_status_card.dart';
import '../widgets/auth_card.dart';
import '../widgets/control_buttons.dart';
import '../widgets/session_status.dart';
import '../widgets/time_status_widget.dart';
import '../widgets/phone_time_sync_widget.dart';
import '../widgets/emergency_reference_widget.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  _MainScreenState createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final my_bluetooth.BluetoothService _bluetoothService =
      my_bluetooth.BluetoothService();
  final SessionService _sessionService = SessionService();
  final DeviceService _deviceService = DeviceService();
  final CommandService _commandService = CommandService();
  final DialogUtils _dialogUtils = DialogUtils();

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  final TextEditingController _codeController = TextEditingController();

  // UUIDs del ESP32 (manteniendo las originales)
  final String serviceUUID = "6E400001-B5A3-F393-E0A9-E50E24DCCA9E";
  final String rxCharacteristicUUID = "6E400002-B5A3-F393-E0A9-E50E24DCCA9E";
  final String txCharacteristicUUID = "6E400003-B5A3-F393-E0A9-E50E24DCCA9E";

  Timer? _cleanupTimer;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);
    _initializeAnimations();
    _initializeServices();
    _startTimers();
    _startCleanupTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    switch (state) {
      case AppLifecycleState.paused:
        _handleAppPaused();
        break;

      case AppLifecycleState.resumed:
        _handleAppResumed();
        break;

      case AppLifecycleState.inactive:
        break;

      case AppLifecycleState.detached:
        _handleAppClosed();
        break;

      default:
        break;
    }
  }

  Future<void> _handleAppPaused() async {
    try {
      // Detener todos los servicios
      _stopHeartbeat();
      _stopSessionTimeout();
      _stopPhoneTimeSync();

      // Desconectar dispositivo Bluetooth
      if (_deviceService.currentState.connectedDevice != null) {
        try {
          await _deviceService.currentState.connectedDevice!.disconnect();
          print('🔌 Dispositivo Bluetooth desconectado');
        } catch (e) {
          print('⚠️ Error desconectando Bluetooth: $e');
        }
      }

      // Invalidar sesión en Supabase
      await SupabaseService().invalidateSessionOnBackground();

      // Limpiar estado local
      _deviceService.partialUpdate({
        'isAuthorized': false,
        'isConnected': false,
        'isAuthenticating': false,
        'isEmergencyModeActive': false,
      });

      print('✅ Sesión invalidada por minimizar app');
    } catch (e) {
      print('❌ Error al pausar app: $e');
    }
  }

  // 🆕 Manejar app resumida
  Future<void> _handleAppResumed() async {
    try {
      // Verificar si hay sesión válida
      final operator = await SupabaseService().validateSession();

      if (operator == null) {
        // No hay sesión válida, redirigir a login
        print('❌ No hay sesión válida - Redirigiendo a login');
        await _logoutOperatorAndGoToLogin();
      } else {
        // Sesión válida (esto no debería pasar normalmente)
        print('✅ Sesión válida encontrada: ${operator.name}');
        _showInfoDialog(
            'Sesión activa', 'Por seguridad, debe reiniciar sesión.');
        await _logoutOperatorAndGoToLogin();
      }
    } catch (e) {
      print('❌ Error al resumir app: $e');
      await _logoutOperatorAndGoToLogin();
    }
  }

  void _showInfoDialog(String title, String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Color(0xFF1A1D3A),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.info, color: Colors.blue, size: 30),
              SizedBox(width: 10),
              Text(
                title,
                style:
                    TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Text(
            message,
            style: TextStyle(color: Colors.white70),
            textAlign: TextAlign.center,
          ),
          actions: [
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text('Entendido', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  // 🆕 Manejar cierre de app
  Future<void> _handleAppClosed() async {
    await SupabaseService().invalidateSessionOnBackground();
  }

  void _initializeAnimations() {
    _pulseController = AnimationController(
      duration: Duration(seconds: 2),
      vsync: this,
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.8, end: 1.2).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  void _initializeServices() {
    // Configurar callbacks de servicios
    _sessionService.onSessionWarning = _showSessionWarningDialog;
    _sessionService.onSessionExpired = _autoCloseSession;
    _sessionService.onSessionExtended = _onSessionExtended;

    _commandService.onSessionReset =
        (String command, String data) => _resetSessionTimeout();

    // Inicializar Bluetooth
    Timer(Duration(milliseconds: 1000), () {
      _initializeBluetoothAndConnect();
    });
  }

  void _startTimers() {
    _deviceService.startStatusUpdates();
    _deviceService.startAlarmCountdown();
    _deviceService.startTimeDisplay();
    _deviceService.startPhoneTimeSync();
  }

  void _startCleanupTimer() {
    _cleanupTimer = Timer.periodic(Duration(minutes: 5), (timer) async {
      await SupabaseService().cleanupExpiredNotifications();
    });
  }

  // ==================== MÉTODOS DE BLUETOOTH (MANTENIENDO CÓDIGO ORIGINAL) ====================

  Future<void> _initializeBluetoothAndConnect() async {
    _deviceService
        .partialUpdate({'connectionStatus': "Inicializando Bluetooth..."});

    try {
      bool permissionsGranted = await _requestBluetoothPermissions();
      if (!permissionsGranted) {
        _deviceService.partialUpdate(
            {'connectionStatus': "Permisos de Bluetooth denegados"});
        _showPermissionDialog();
        return;
      }

      if (await FlutterBluePlus.isAvailable == false) {
        _deviceService.partialUpdate({
          'connectionStatus': "Bluetooth no disponible en este dispositivo"
        });
        return;
      }

      bool bluetoothEnabled = await _enableBluetoothIfNeeded();
      if (!bluetoothEnabled) {
        _deviceService.partialUpdate(
            {'connectionStatus': "No se pudo activar Bluetooth"});
        return;
      }

      _deviceService.partialUpdate(
          {'connectionStatus': "Bluetooth activado. Iniciando búsqueda..."});

      await Future.delayed(Duration(milliseconds: 1000));
      _startAutoConnection();
    } catch (e) {
      _deviceService.partialUpdate(
          {'connectionStatus': "Error inicializando Bluetooth: $e"});
    }
  }

  Future<bool> _requestBluetoothPermissions() async {
    _deviceService.partialUpdate(
        {'connectionStatus': "Solicitando permisos de Bluetooth..."});

    List<Permission> permissions = [
      Permission.bluetooth,
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
      Permission.bluetoothAdvertise,
      Permission.location,
    ];

    Map<Permission, PermissionStatus> statuses = await permissions.request();

    bool bluetoothGranted = statuses[Permission.bluetooth]?.isGranted ?? false;
    bool connectGranted =
        statuses[Permission.bluetoothConnect]?.isGranted ?? false;
    bool scanGranted = statuses[Permission.bluetoothScan]?.isGranted ?? false;
    bool locationGranted = statuses[Permission.location]?.isGranted ?? false;

    return (bluetoothGranted || connectGranted) &&
        scanGranted &&
        locationGranted;
  }

  Future<bool> _enableBluetoothIfNeeded() async {
    _deviceService.partialUpdate(
        {'connectionStatus': "Verificando estado de Bluetooth..."});

    BluetoothAdapterState currentState =
        await FlutterBluePlus.adapterState.first;

    if (currentState == BluetoothAdapterState.on) {
      return true;
    }

    _deviceService
        .partialUpdate({'connectionStatus': "Activando Bluetooth..."});

    try {
      if (await FlutterBluePlus.isSupported == false) {
        return false;
      }

      await _showBluetoothActivationDialog();

      await for (BluetoothAdapterState state in FlutterBluePlus.adapterState) {
        if (state == BluetoothAdapterState.on) {
          return true;
        }
        if (state == BluetoothAdapterState.off) {
          await Future.delayed(Duration(seconds: 1));
          break;
        }
      }

      return false;
    } catch (e) {
      return false;
    }
  }

  Future<void> _showBluetoothActivationDialog() async {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Color(0xFF1A1D3A),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.bluetooth, color: Colors.blue, size: 30),
              SizedBox(width: 10),
              Text(
                'Activar Bluetooth',
                style:
                    TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Text(
            'Para conectar con el dispositivo MANTIS, necesitamos activar el Bluetooth. ¿Desea activarlo ahora?',
            style: TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                _deviceService.partialUpdate(
                    {'connectionStatus': "Bluetooth requerido para continuar"});
              },
              child: Text('Cancelar', style: TextStyle(color: Colors.red)),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(context).pop();
                await FlutterBluePlus.turnOn();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: Text('Activar', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  void _showPermissionDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Color(0xFF1A1D3A),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.warning, color: Colors.orange, size: 30),
              SizedBox(width: 10),
              Text(
                'Permisos Requeridos',
                style:
                    TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Text(
            'La aplicación necesita permisos de Bluetooth para funcionar correctamente. Por favor, conceda los permisos en la configuración.',
            style: TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: Text('Cancelar', style: TextStyle(color: Colors.red)),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(context).pop();
                await openAppSettings();
                Timer(Duration(seconds: 2), () {
                  _initializeBluetoothAndConnect();
                });
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: Text('Abrir Configuración',
                  style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  void _startAutoConnection() async {
    _deviceService.partialUpdate({
      'isAutoConnecting': true,
      'connectionStatus': "Buscando CAJA MANTIS...",
    });

    if (await FlutterBluePlus.isAvailable == false) {
      _deviceService.partialUpdate({
        'connectionStatus': "Bluetooth no disponible",
        'isAutoConnecting': false,
      });
      return;
    }

    if (await FlutterBluePlus.adapterState.first != BluetoothAdapterState.on) {
      _deviceService.partialUpdate({
        'connectionStatus': "Bluetooth desactivado",
        'isAutoConnecting': false,
      });
      return;
    }

    _scanForESP32();
  }

  void _scanForESP32() async {
    if (_deviceService.currentState.isScanning) return;

    _deviceService.partialUpdate({
      'isScanning': true,
      'connectionStatus': "Escaneando dispositivos...",
    });

    try {
      await FlutterBluePlus.stopScan();
      await FlutterBluePlus.startScan(
        timeout: Duration(seconds: 15),
        androidUsesFineLocation: false,
      );

      StreamSubscription? scanSubscription;
      scanSubscription = FlutterBluePlus.scanResults.listen((results) {
        for (ScanResult result in results) {
          String deviceName = result.device.platformName;

          if (deviceName == "CAJA MANTIS" ||
              deviceName.contains("CAJA") ||
              deviceName.contains("MANTIS") ||
              deviceName == "ESP32_Gateway" ||
              deviceName.contains("ESP32") ||
              deviceName.contains("Gateway")) {
            scanSubscription?.cancel();
            FlutterBluePlus.stopScan();
            _connectToDevice(result.device);
            return;
          }
        }
      });

      Timer(Duration(seconds: 15), () {
        scanSubscription?.cancel();
        FlutterBluePlus.stopScan();
        _deviceService.partialUpdate({'isScanning': false});
        if (!_deviceService.currentState.isConnected) {
          _deviceService
              .partialUpdate({'connectionStatus': "CAJA MANTIS no encontrada"});
          _scheduleReconnect();
        }
      });
    } catch (e) {
      _deviceService.partialUpdate({
        'isScanning': false,
        'connectionStatus': "Error en el escaneo: $e",
      });
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_deviceService.currentState.reconnectAttempts <
            _deviceService.currentState.maxReconnectAttempts &&
        _deviceService.currentState.isAutoConnecting) {
      _deviceService.partialUpdate({
        'reconnectAttempts': _deviceService.currentState.reconnectAttempts + 1,
        'connectionStatus':
            "Reintentando conexión... (${_deviceService.currentState.reconnectAttempts + 1}/${_deviceService.currentState.maxReconnectAttempts})",
      });

      Timer(Duration(seconds: 5), () {
        if (!_deviceService.currentState.isConnected &&
            _deviceService.currentState.isAutoConnecting) {
          _scanForESP32();
        }
      });
    } else {
      _deviceService.partialUpdate({
        'isAutoConnecting': false,
        'connectionStatus': "No se pudo conectar a CAJA MANTIS",
      });
    }
  }

  Future<void> _connectToDevice(BluetoothDevice device) async {
    try {
      _deviceService.partialUpdate(
          {'connectionStatus': "Conectando a ${device.platformName}..."});

      await device.connect(timeout: Duration(seconds: 10));

      List<BluetoothService> services = await device.discoverServices();

      bool serviceFound = false;
      for (BluetoothService service in services) {
        if (service.uuid.toString().toUpperCase() ==
            serviceUUID.toUpperCase()) {
          serviceFound = true;

          for (BluetoothCharacteristic characteristic
              in service.characteristics) {
            if (characteristic.uuid.toString().toUpperCase() ==
                txCharacteristicUUID.toUpperCase()) {
              _deviceService
                  .partialUpdate({'txCharacteristic': characteristic});
              await characteristic.setNotifyValue(true);
              characteristic.onValueReceived.listen(_onDataReceived);
            }
            if (characteristic.uuid.toString().toUpperCase() ==
                rxCharacteristicUUID.toUpperCase()) {
              _deviceService
                  .partialUpdate({'rxCharacteristic': characteristic});
              _commandService.setupCharacteristics(
                tx: characteristic,
                rx: characteristic,
              );
            }
          }
          break;
        }
      }

      if (!serviceFound) {
        throw Exception("Servicio BLE no encontrado");
      }

      if (_deviceService.currentState.txCharacteristic == null ||
          _deviceService.currentState.rxCharacteristic == null) {
        throw Exception("Características BLE no encontradas");
      }

      device.connectionState.listen((BluetoothConnectionState state) {
        if (state == BluetoothConnectionState.disconnected) {
          _handleDisconnection();
        }
      });

      _deviceService.partialUpdate({
        'connectedDevice': device,
        'isConnected': true,
        'isScanning': false,
        'isAutoConnecting': false,
        'connectionStatus': "Conectado a ${device.platformName}",
        'reconnectAttempts': 0,
      });

      _deviceService.currentState.reconnectTimer?.cancel();
      _deviceService.currentState.scanTimer?.cancel();

      await Future.delayed(Duration(milliseconds: 100));
      _sendPhoneTimeToESP32(); // Enviar tiempo del celular

      await Future.delayed(Duration(milliseconds: 50));
      _commandService.sendCommand("GET_STATUS", "");
    } catch (e) {
      _deviceService.partialUpdate({
        'connectionStatus': "Error de conexión: $e",
        'isScanning': false,
      });

      if (_deviceService.currentState.isAutoConnecting) {
        _scheduleReconnect();
      }
    }
  }

  void _startSessionTimeout() {
    _sessionService.startSessionTimeout();
  }

  void _resetSessionTimeout() {
    if (!_deviceService.currentState.isAuthorized) return;
    _sessionService.resetSessionTimeout();
  }

  void _stopSessionTimeout() {
    _sessionService.stopSessionTimeout();
  }

  void _extendSession() {
    _sessionService.extendSession();
    if (_deviceService.currentState.isConnected &&
        _deviceService.currentState.isAuthorized) {
      _commandService.sendCommand("HEARTBEAT", "extend_session");
    }
    _showSuccessSnackbar(
        "Sesión extendida por ${_sessionService.sessionTimeoutMinutes} minutos más");
  }

  void _clearAllDialogs() {
    _dialogUtils.closeAllDialogs(context);
  }

  void _showSuccessSnackbar(String message) {
    SnackbarUtils.showSuccessSnackbar(context, message);
  }

  void _showErrorSnackbar(String message) {
    SnackbarUtils.showErrorSnackbar(context, message);
  }

  void _showTOTPCodesDialog(String codes) {
    List<String> codeList = codes.split(',');

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Color(0xFF1A1D3A),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            'Codigos Actuales',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Codigos validos:',
                style: TextStyle(color: Colors.white70),
              ),
              SizedBox(
                height: 15,
              ),
              for (int i = 0; i < codeList.length; i++)
                Container(
                  padding: EdgeInsets.all(10),
                  margin: EdgeInsets.only(bottom: 5),
                  decoration: BoxDecoration(
                    color: i == 1
                        ? Colors.green.withOpacity(0.2)
                        : Colors.blue.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: i == 1 ? Colors.green : Colors.blue,
                      width: i == 1 ? 2 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Text(
                        codeList[i],
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'monospace'),
                      ),
                      Spacer(),
                      Text(
                        i == 0
                            ? 'Anterior'
                            : i == 1
                                ? 'ACTUAL'
                                : 'Siguiente',
                        style: TextStyle(
                          color: i == 1 ? Colors.green : Colors.blue,
                          fontSize: 12,
                        ),
                      )
                    ],
                  ),
                )
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                'OK',
                style: TextStyle(color: Colors.white),
              ),
            )
          ],
        );
      },
    );
  }

  void _showGpsStatusDialog(
      String mode, String gpsValid, String timeSource, String unixTime) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Color(0xFF1A1D3A),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(
                gpsValid == '1' ? Icons.gps_fixed : Icons.gps_off,
                color: gpsValid == '1' ? Colors.green : Colors.red,
                size: 30,
              ),
              SizedBox(width: 10),
              Text(
                'Estado del Sistema',
                style:
                    TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildStatusRow("Modo", mode == "TEST" ? "Prueba" : "Producción"),
              _buildStatusRow("GPS", gpsValid == '1' ? "Válido" : "Inválido"),
              _buildStatusRow("Fuente de Tiempo", timeSource),
              if (_deviceService.currentState.lastGpsSync > 0)
                _buildStatusRow("Última Sincronización",
                    "${_deviceService.currentState.lastGpsSync}s atrás"),
              _buildStatusRow(
                  "Referencia Temporal", _formatUnixTimeForDisplay(unixTime)),
            ],
          ),
          actions: [
            ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: Text(
                  'OK',
                  style: TextStyle(color: Colors.white),
                )),
          ],
        );
      },
    );
  }

  Widget _buildStatusRow(String label, String value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(
            "$label: ",
            style:
                TextStyle(color: Colors.white70, fontWeight: FontWeight.bold),
          ),
          Expanded(
              child: Text(
            value,
            style: TextStyle(color: Colors.white),
          ))
        ],
      ),
    );
  }

  String _formatUnixTimeForDisplay(String unixTime) {
    try {
      int timestamp = int.parse(unixTime);
      DateTime dateTime = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
      return "${dateTime.day.toString().padLeft(2, '0')}/${dateTime.month.toString().padLeft(2, '0')}/${dateTime.year} ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}:${dateTime.second.toString().padLeft(2, '0')}";
    } catch (e) {
      return "Formato inválido";
    }
  }

  void _handleDisconnection() {
    _clearAllDialogs();
    _stopSessionTimeout();
    _limpiarEstadoCompleto();
    _stopPhoneTimeSync();

    if (_deviceService.currentState.isAutoConnecting) {
      Timer(Duration(seconds: 3), () {
        if (!_deviceService.currentState.isConnected) {
          _deviceService.partialUpdate({'reconnectAttempts': 0});
          _scanForESP32();
        }
      });
    }
  }

  // ==================== MÉTODOS DE COMANDOS Y PROCESAMIENTO ====================

  void _onDataReceived(List<int> value) {
    String message = utf8.decode(value);
    message = message.trim();
    List<String> parts = message.split(':');

    if (parts.length >= 2) {
      String command = parts[0].trim().toUpperCase();
      String data = parts.length > 1 ? parts.sublist(1).join(':').trim() : '';

      _processIncomingCommand(command, data);
    }
  }

  void _processIncomingCommand(String command, String data) {
    setState(() {
      switch (command) {
        case "STATUS":
          _processStatusMessage(data);
          break;
        case "AUTH_SUCCESS":
          _handleAuthSuccess();
          break;
        case "AUTH_FAILED":
          _handleAuthFailed();
          break;
        case "DEVICE_ID":
          _deviceService.partialUpdate({'deviceIdFromESP': data});
          break;
        case "EMERGENCY_RELAY_AUTH_SUCCESS":
          _handleEmergencyRelayAuthSuccess();
          break;
        case "REQUEST_PHONE_TIME":
          _processPhoneTimeSyncRequest(data);
          break;
        case "PHONE_TIME_SYNC":
          _processPhoneTimeSync(data);
          break;
        case "EMERGENCY_RELAY_AUTH_FAILED":
          _handleEmergencyRelayAuthFailed();
          break;
        case "TIME":
          _processTimeMessage(data);
          break;
        case "TOTP_CODES":
          _showTOTPCodesDialog(data);
          break;
        case "DOOR":
          _processDoorMessage(data);
          break;
        case "PONG":
          _showSuccessSnackbar("Conexión OK: $data");
          break;
        case "UNIX_TIME":
          _processUnixTimeMessage(data);
          break;
        case "EMERGENCY_TIME":
          _processEmergencyTime(data);
          break;
        case "GPS_STATUS":
          _processGpsStatusMessage(data);
          break;
        case "AUTH_EMERGENCY_SUCCESS":
          _handleAuthEmergencySuccess();
          break;
        case "AUTH_EMERGENCY_FAILED":
          _handleAuthEmergencyFailed();
          break;
        case "DOOR_BACKUP":
          _processDoorBackup(data);
          break;
        case "SECURITY":
          _handleSecurityMessage(data);
          break;
        case "ERROR":
          _handleErrorMessage(data);
          break;
        default:
          break;
      }
    });
  }

  void _processStatusMessage(String statusData) {
    Map<String, String> statusMap = {};
    try {
      List<String> pairs = statusData.split(',');
      for (String pair in pairs) {
        List<String> keyValue = pair.split('=');
        if (keyValue.length == 2) {
          String key = keyValue[0].trim();
          String value = keyValue[1].trim();
          statusMap[key] = value;
        }
      }

      String deviceIdRaw = statusMap['ID'] ?? 'Desconocido';
      String authStatus = statusMap['AUTH'] ?? '0';
      String alarmState = statusMap['ALARM'] ?? '0';
      String doorState = statusMap['DOOR'] ?? '0';
      String gpsStatus = statusMap['GPS'] ?? '0';
      String timeValue = statusMap['TIME'] ?? '0';
      String mode = statusMap['MODE'] ?? 'UNKNOWN';

      _deviceService.partialUpdate({
        'deviceIdFromESP': deviceIdRaw,
        'isAuthorized': authStatus == '1',
        'isAlarmActive': alarmState == '1',
        'isDoorOpen': doorState == '1',
        'doorStatus': doorState == '1' ? "ABIERTA" : "CERRADA",
        'alarmStatus': alarmState == '1' ? "ACTIVA" : "INACTIVA",
      });

      String newDeviceStatus = "ID: $deviceIdRaw\n";
      newDeviceStatus +=
          "Autorización: ${authStatus == '1' ? 'Autorizada' : 'No autorizada'}\n";
      newDeviceStatus +=
          "Puerta: ${doorState == '1' ? 'ABIERTA' : 'CERRADA'}\n";
      newDeviceStatus +=
          "Alarma: ${alarmState == '1' ? 'ACTIVA' : 'INACTIVA'}\n";

      _deviceService.partialUpdate({'deviceStatus': newDeviceStatus});
    } catch (e) {
      _deviceService.partialUpdate(
          {'deviceStatus': "Error procesando estado: $statusData"});
      _showErrorDialog("Error procesando estado del dispositivo");
    }
  }

  void _handleAuthSuccess() {
    _deviceService.partialUpdate({
      'authMessage': "✓ Acceso autorizado",
      'isAuthenticating': false,
      'isAuthorized': true,
    });

    _startHeartbeat();
    _startSessionTimeout();
    _showSuccessDialog();
    _registerAccessInSupabase(
      accessCode: _deviceService.currentState.totpCode,
      accessType: 'NORMAL',
      validationResult: true,
    );
    Timer(Duration(milliseconds: 500), () {
      _commandService.sendCommand("GET_STATUS", "");
    });
  }

  void _handleAuthFailed() {
    _deviceService.partialUpdate({
      'authMessage': "✗ Código incorrecto",
      'isAuthenticating': false,
      'isAuthorized': false,
    });
    _stopHeartbeat();
    _stopSessionTimeout();
    _showErrorDialog("Código incorrecto. Intente nuevamente.");
  }

  void _handleEmergencyRelayAuthSuccess() {
    _deviceService.partialUpdate({
      'authMessage': "✓ Acceso de emergencia autorizado - Relé backup",
      'isAuthenticating': false,
      'isAuthorized': true,
      'isEmergencyModeActive': false,
    });
    _startHeartbeat();
    _startSessionTimeout();
    _showSuccessDialog();
    _registerAccessInSupabase(
      accessCode: _deviceService.currentState.totpCode,
      accessType: 'EMERGENCY',
      validationResult: true,
    );
    Timer(Duration(milliseconds: 500), () {
      _commandService.sendCommand("GET_STATUS", "");
    });
  }

  void _registerAccessInSupabase({
    required String accessCode,
    required String accessType,
    required bool validationResult,
  }) async {
    try {
      final operator = await SupabaseService().validateSession();
      if (operator == null) {
        print("❌ No se pudo obtener el operario para registrar el acceso");
        // Debug: verificar por qué falla la sesión
        await _debugSession();
        return;
      }

      String deviceLogicalId = _deviceService.currentState.deviceIdFromESP;
      if (deviceLogicalId.isEmpty) {
        print("❌ No hay deviceId");
        return;
      }

      print("✅ Operario obtenido: ${operator.name} (ID: ${operator.id})");
      print("✅ Dispositivo lógico: $deviceLogicalId");

      await SupabaseService().registerAccess(
        operatorId: operator.id,
        deviceLogicalId: deviceLogicalId, // Pasar el ID lógico
        accessCode: accessCode,
        accessType: accessType,
        validationResult: validationResult,
      );
    } catch (e) {
      print("❌ Error registrando acceso a Supabase: $e");
    }
  }

// Función de debug para la sesión
  Future<void> _debugSession() async {
    try {
      final storage = FlutterSecureStorage();
      final sessionData = await storage.read(key: 'operator_session');
      print('🔍 Datos de sesión en SecureStorage: $sessionData');

      if (sessionData != null) {
        final session = OperatorSession.fromJsonString(sessionData);
        print('🔍 Sesión parseada: ${session?.toJson()}');
        print(
            '🔍 Sesión expirada: ${session?.expiresAt.isBefore(DateTime.now())}');
      }
    } catch (e) {
      print('❌ Error en debug session: $e');
    }
  }

  void _processPhoneTimeSyncRequest(String data) {
    if (data.contains("GPS_UNAVAILABLE")) {
      _sendPhoneTimeToESP32();
    }
  }

  void _processPhoneTimeSync(String data) {
    if (data.contains("SUCCESS")) {
      _deviceService.partialUpdate({
        'isPhoneTimeSynced': true,
        'lastPhoneTimeSync': DateTime.now(),
      });
      _showSuccessSnackbar("Celular sincronizado correctamente");
    } else if (data.contains("ERROR")) {
      _showErrorSnackbar("Error sincronizando el celular");
    }
  }

  void _handleEmergencyRelayAuthFailed() {
    _deviceService.partialUpdate({
      'authMessage': "✗ Código de emergencia incorrecto",
      'isAuthenticating': false,
      'isAuthorized': false,
      'isEmergencyModeActive': false,
    });
    _stopHeartbeat();
    _stopSessionTimeout();
    _showErrorDialog("Código de emergencia incorrecto. Intente nuevamente.");
  }

  void _processTimeMessage(String data) {
    List<String> timeData = data.split(',');
    if (timeData.length >= 2) {
      String timestamp = timeData[0];
      String source = timeData[1];
      _showSuccessSnackbar("Tiempo: $timestamp (Fuente: $source)");
    }
  }

  void _processUnixTimeMessage(String data) {
    List<String> timeData = data.split(',');
    if (timeData.length >= 2) {
      String timestamp = timeData[0];
      String source = timeData[1];

      _deviceService.partialUpdate({
        'currentUnixTime': timestamp,
        'timeSource': source,
        'lastTimeUpdate': DateTime.now(),
        'isTimeValid':
            source.contains("GPS_VALID") || source.contains("COMPILE_TIME"),
        'isGpsValid': source.contains("GPS_VALID"),
      });
    }
  }

  void _processEmergencyTime(String data) {
    if (_deviceService.currentState.isEmergencyModeActive) {
      _deviceService.partialUpdate({'emergencyTimeCode': data});
    }
  }

  void _processGpsStatusMessage(String data) {
    Map<String, String> statusMap = {};
    try {
      List<String> pairs = data.split(',');
      for (String pair in pairs) {
        List<String> keyValue = pair.split('=');
        if (keyValue.length == 2) {
          statusMap[keyValue[0].trim()] = keyValue[1].trim();
        }
      }

      String mode = statusMap['MODE'] ?? 'UNKNOWN';
      String gpsValid = statusMap['GPS_VALID'] ?? '0';
      String timeSource = statusMap['TIME_SOURCE'] ?? 'UNKNOWN';
      String unixTime = statusMap['UNIX_TIME'] ?? '0';

      _deviceService.partialUpdate({
        'isGpsValid': gpsValid == '1',
        'gpsStatus': gpsValid == '1' ? "GPS VÁLIDO" : "GPS INVÁLIDO",
      });

      if (statusMap.containsKey('LAST_SYNC')) {
        _deviceService.partialUpdate({
          'lastGpsSync': int.tryParse(statusMap['LAST_SYNC'] ?? '0') ?? 0,
        });
      }

      _showGpsStatusDialog(mode, gpsValid, timeSource, unixTime);
    } catch (e) {
      _showErrorDialog("Error procesando estado GPS: $data");
    }
  }

  void _handleAuthEmergencySuccess() {
    _deviceService.partialUpdate({
      'authMessage': "✓ Acceso de emergencia autorizado",
      'isAuthenticating': false,
      'isAuthorized': true,
      'isEmergencyModeActive': false,
    });
    _startHeartbeat();
    _startSessionTimeout();
    _showSuccessDialog();
    _registerAccessInSupabase(
      accessCode: _deviceService.currentState.totpCode,
      accessType: 'EMERGENCY',
      validationResult: true,
    );
    Timer(Duration(milliseconds: 500), () {
      _commandService.sendCommand("GET_STATUS", "");
    });
  }

  void _handleAuthEmergencyFailed() {
    _deviceService.partialUpdate({
      'authMessage': "✗ Código de emergencia incorrecto",
      'isAuthenticating': false,
      'isAuthorized': false,
    });
    _stopHeartbeat();
    _stopSessionTimeout();
    _showErrorDialog("Código de emergencia incorrecto. Intente nuevamente.");
  }

  void _processDoorMessage(String data) {
    if (data.contains("Abierta")) {
      _showSuccessSnackbar("Puerta abierta exitosamente");
    }
  }

  void _processDoorBackup(String data) {
    if (data.contains("Abierta")) {
      _showSuccessSnackbar("Puerta abierta con sistema de respaldo");
    }
  }

  void _handleSecurityMessage(String data) {
    if (data.contains("No autorizado") || data.contains("no autorizado")) {
      _deviceService.partialUpdate({'isAuthorized': false});
      _stopHeartbeat();
      _showErrorDialog("Acceso denegado: $data");
    } else if (data.contains("Sesión expirada") || data.contains("expirada")) {
      _deviceService.partialUpdate({'isAuthorized': false});
      _stopHeartbeat();
      _showErrorDialog("Sesión expirada por inactividad");
    } else if (data.contains("Autorización requerida")) {
      _deviceService
          .partialUpdate({'authMessage': "Dispositivo requiere autorización"});
    } else if (data.contains("Dispositivo ya autorizado")) {
      _showErrorDialog("Ya hay otro dispositivo autorizado conectado");
    } else {
      _deviceService.partialUpdate({'authMessage': "Seguridad: $data"});
    }
  }

  void _handleErrorMessage(String data) {
    if (data.contains("Cédula") || data.contains("cedula")) {
      _showErrorDialog("Error de cédula: $data");
      _deviceService.partialUpdate({'isAuthenticating': false});
    } else if (data.contains("Formato inválido")) {
      _showErrorDialog("Formato de comando inválido");
    } else if (data.contains("Comando desconocido")) {
      _showErrorDialog("Comando no reconocido por el dispositivo");
    } else {
      _showErrorDialog("Error: $data");
    }
  }

  // ==================== MÉTODOS DE UI Y DIÁLOGOS ====================

  Widget _buildPhoneTimeSyncWidget(DeviceState deviceState) {
    if (!deviceState.isConnected || deviceState.isGpsValid)
      return SizedBox.shrink();

    return PhoneTimeSyncWidget(
      deviceState: deviceState,
      onSyncTime: _sendPhoneTimeToESP32,
      isRequestingPhoneTime: deviceState.isRequestingPhoneTime,
    );
  }

  Widget _buildHeader(DeviceState deviceState) {
    return Row(
      children: [
        AnimatedBuilder(
          animation: _pulseAnimation,
          builder: (context, child) {
            return Transform.scale(
              scale: deviceState.isConnected ? 1.0 : _pulseAnimation.value,
              child: Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: deviceState.isConnected
                        ? [Colors.green, Colors.lightGreen]
                        : [Colors.cyan, Colors.blue],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color:
                          (deviceState.isConnected ? Colors.green : Colors.cyan)
                              .withOpacity(0.5),
                      blurRadius: 15,
                      spreadRadius: 3,
                    ),
                  ],
                ),
                child: Icon(
                  deviceState.isConnected ? Icons.wifi : Icons.router,
                  color: Colors.white,
                  size: 30,
                ),
              ),
            );
          },
        ),
        SizedBox(width: 15),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mantis Control',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              Text(
                'Control Center',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: () {
            if (deviceState.isAutoConnecting) {
              _deviceService.partialUpdate({'isAutoConnecting': false});
              _deviceService.currentState.reconnectTimer?.cancel();
              _deviceService.currentState.scanTimer?.cancel();
              FlutterBluePlus.stopScan();
              _deviceService.partialUpdate(
                  {'connectionStatus': "Auto-conexión detenida"});
            } else {
              _startAutoConnection();
            }
          },
          icon: Icon(
            deviceState.isAutoConnecting ? Icons.stop : Icons.refresh,
            color: Colors.white,
            size: 28,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF0A0E27),
              Color(0xFF1A1D3A),
              Color(0xFF2D3748),
            ],
          ),
        ),
        child: SafeArea(
          child: StreamBuilder<DeviceState>(
            stream: _deviceService.stateStream,
            initialData: _deviceService.currentState,
            builder: (context, snapshot) {
              final deviceState = snapshot.data!;

              return SingleChildScrollView(
                padding: EdgeInsets.all(20),
                child: Column(
                  children: [
                    _buildHeader(deviceState),
                    SizedBox(height: 30),
                    ConnectionStatusWidget(
                      status: deviceState.connectionStatus,
                      isConnected: deviceState.isConnected,
                      isScanning: deviceState.isScanning,
                    ),
                    SizedBox(height: 20),
                    /*_buildTOTPNotifications(deviceState), */
                    if (deviceState.isConnected)
                      TimeStatusWidget(deviceState: deviceState),
                    if (deviceState.isConnected) SizedBox(height: 20),
                    if (deviceState.isConnected && !deviceState.isGpsValid)
                      SizedBox(height: 10),
                    if (deviceState.isConnected)
                      DeviceStatusCard(deviceState: deviceState),
                    if (deviceState.isConnected) SizedBox(height: 20),
                    if (deviceState.isConnected)
                      AuthCard(deviceState: deviceState),
                    SizedBox(height: 30),
                    SessionStatusWidget(
                      deviceState: deviceState,
                      onExtendSession: _extendSession,
                    ),
                    if (deviceState.isEmergencyModeActive)
                      EmergencyReferenceWidget(
                        deviceState: deviceState,
                        onShowEmergencyDialog: _showEmergencyTOTPDialog,
                        onStopEmergency: _stopEmergencyMode,
                        onRefreshTime: _refreshEmergencyTime,
                        onCopyCode: _copyReferenceCode,
                      ),
                    ControlButtons(
                      deviceState: deviceState,
                      onScanDevices: _scanForDevices,
                      onNormalAuth: _startTOTPAuthentication,
                      onEmergencyAuth: _startEmergencyMode,
                      onOpenDoor: _openDoor,
                      onGetStatus: _requestStatus,
                      onSendPing: _sendPing,
                      onLogout: _cerrarSesion,
                      onGetGpsStatus: _getGpsStatus,
                    ),
                    SizedBox(height: 20),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

/*   Widget _buildTOTPNotifications(DeviceState deviceState) {
    return StreamBuilder<List<TOTPNotification>>(
      stream: SupabaseService().getTOTPNotificationsStream(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return SizedBox.shrink();
        }

        if (snapshot.hasError) {
          print(' Error en stream de notificaciones: ${snapshot.error}');
          return SizedBox.shrink();
        }

        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return SizedBox.shrink();
        }

        final notifications = snapshot.data!;

        return Container(
          width: double.infinity,
          padding: EdgeInsets.all(16),
          margin: EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF4F46E5),
                Color(0xFF7C3AED),
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.purple.withOpacity(0.3),
                blurRadius: 10,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.notifications, color: Colors.white, size: 24),
                  SizedBox(width: 8),
                  Text(
                    'Códigos de Acceso',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Spacer(),
                  IconButton(
                    onPressed: () =>
                        _showTOTPNotificationsDialog(notifications),
                    icon: Icon(Icons.expand_more, color: Colors.white),
                  ),
                ],
              ),
              SizedBox(height: 8),
              ...notifications.take(2).map(
                  (notification) => _buildTOTPNotificationItem(notification)),
              if (notifications.length > 2)
                TextButton(
                  onPressed: () => _showTOTPNotificationsDialog(notifications),
                  child: Text(
                    'Ver ${notifications.length - 2} más',
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
 */
  Widget _buildTOTPNotificationItem(TOTPNotification notification) {
    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Orden: ${notification.workOrderNumber}',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(
                  height: 4,
                ),
                Text(
                  'Codigo: ${notification.totpCode}',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'monospace'),
                ),
                SizedBox(
                  height: 4,
                ),
                Text(
                  'Expira: ${_formatTime(notification.expiresAt)}',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => _copyTOTPCode(notification.totpCode),
            icon: Icon(
              Icons.content_copy,
              color: Colors.white,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }

  void _showTOTPNotificationsDialog(List<TOTPNotification> notifications) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Color(0xFF1A1D3A),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.notifications, color: Colors.purple, size: 30),
              SizedBox(
                width: 10,
              ),
              Text(
                'Codigos de Acceso',
                style:
                    TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Container(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: notifications.length,
              itemBuilder: (context, index) {
                final notification = notifications[index];
                return _buildTOTPNotificationDialogItem(notification);
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Cerrar',
                style: TextStyle(color: Colors.grey),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTOTPNotificationDialogItem(TOTPNotification notification) {
    final isExpired = notification.expiresAt.isBefore(DateTime.now());

    return Container(
      margin: EdgeInsets.only(bottom: 12),
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isExpired ? Colors.grey.withOpacity(0.2) : Color(0xFF2D3748),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: isExpired ? Colors.grey : Colors.blue.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.work,
                  color: isExpired ? Colors.grey : Colors.blue, size: 16),
              SizedBox(width: 8),
              Text(
                'Orden: ${notification.workOrderNumber}',
                style: TextStyle(
                  color: isExpired ? Colors.grey : Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Spacer(),
              if (isExpired)
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.grey,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'EXPIRADO',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Código de Acceso',
                      style: TextStyle(
                          color: isExpired ? Colors.grey : Colors.white70,
                          fontSize: 12),
                    ),
                    SizedBox(height: 4),
                    Text(
                      notification.totpCode,
                      style: TextStyle(
                        color: isExpired ? Colors.grey : Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
              if (!isExpired)
                Column(
                  children: [
                    IconButton(
                      onPressed: () => _copyTOTPCode(notification.totpCode),
                      icon: Icon(Icons.content_copy,
                          color: Colors.blue, size: 20),
                    ),
                    Text(
                      'Copiar',
                      style: TextStyle(color: Colors.blue, fontSize: 10),
                    ),
                  ],
                ),
            ],
          ),
          SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.access_time,
                  color: isExpired ? Colors.grey : Colors.orange, size: 14),
              SizedBox(width: 4),
              Text(
                isExpired
                    ? 'Expirado'
                    : 'Expira: ${_formatTime(notification.expiresAt)}',
                style: TextStyle(
                  color: isExpired ? Colors.grey : Colors.orange,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _copyTOTPCode(String code) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Codigo copiado: $code'),
      backgroundColor: Colors.green,
    ));
  }

  String _formatTime(DateTime dateTime) {
    try {
      final localDate = dateTime.toLocal();
      return '${localDate.hour.toString().padLeft(2, '0')}:${localDate.minute.toString().padLeft(2, '0')}';
    } catch (e) {
      return '--:--';
    }
  }

  void _onSessionExtended() {
    // Callback cuando se extiende la sesión
  }

// Métodos de heartbeat
  void _startHeartbeat() {
    _deviceService.currentState.heartbeatTimer?.cancel();
    _deviceService.currentState.heartbeatTimer =
        Timer.periodic(Duration(seconds: 30), (timer) {
      if (_deviceService.currentState.isConnected &&
          _deviceService.currentState.isAuthorized) {
        _commandService.sendCommand("PING", "heartbeat");
      }
    });
  }

  void _stopHeartbeat() {
    _deviceService.currentState.heartbeatTimer?.cancel();
  }

// Métodos para el widget de emergencia
  void _refreshEmergencyTime() {
    if (_deviceService.currentState.isConnected) {
      _commandService.sendCommand("GET_UNIX_TIME", "");
      _showSuccessSnackbar("Actualizando código...");
    }
  }

  void _copyReferenceCode() {
    String referenceNumber =
        _generateReferenceNumber(_deviceService.currentState.currentUnixTime);
    Clipboard.setData(ClipboardData(text: referenceNumber));
    _showSuccessSnackbar("Código copiado: $referenceNumber");
  }

  String _generateReferenceNumber(String unixTime) {
    if (unixTime.isEmpty) {
      DateTime now = DateTime.now().toUtc();
      int phoneUnixTime = (now.millisecondsSinceEpoch / 1000).round();
      int hourlyTime = (phoneUnixTime ~/ 3600) * 3600;
      unixTime = hourlyTime.toString();
    }

    String digits = unixTime.padLeft(10, '0');

    List<String> groups = [];
    if (digits.length >= 10) {
      groups.add(digits.substring(0, 3));
      groups.add(digits.substring(3, 7));
      groups.add(digits.substring(7, 10));
    } else {
      // Fallback: dividir en grupos de 3
      for (int i = 0; i < digits.length; i += 3) {
        int end = (i + 3 < digits.length) ? i + 3 : digits.length;
        groups.add(digits.substring(i, end));
      }
    }

    return groups.join('-');
  }

  void _startReferenceUpdateTimer() {
    _deviceService.currentState.referenceUpdateTimer?.cancel();
    _deviceService.partialUpdate({'referenceUpdateProgress': 0});

    if (_deviceService.currentState.isConnected) {
      _commandService.sendCommand("GET_UNIX_TIME", "");
    }

    _deviceService.currentState.referenceUpdateTimer =
        Timer.periodic(Duration(seconds: 1), (timer) {
      if (!_deviceService.currentState.isEmergencyModeActive) {
        timer.cancel();
        return;
      }

      _deviceService.partialUpdate({
        'referenceUpdateProgress':
            _deviceService.currentState.referenceUpdateProgress + 1
      });

      if (_deviceService.currentState.referenceUpdateProgress >= 3600) {
        _deviceService.partialUpdate({'referenceUpdateProgress': 0});
        if (_deviceService.currentState.isConnected) {
          _commandService.sendCommand("GET_UNIX_TIME", "");
        }
      }
    });
  }

  // ==================== MÉTODOS DE NEGOCIO (MANTENIENDO CÓDIGO ORIGINAL) ====================

  void _scanForDevices() {
    _deviceService
        .partialUpdate({'reconnectAttempts': 0, 'isAutoConnecting': true});
    _scanForESP32();
  }

  void _startTOTPAuthentication() {
    if (!_deviceService.currentState.isConnected) {
      _showErrorDialog("Dispositivo no conectado");
      return;
    }

    _deviceService.partialUpdate({
      'isAuthenticating': true,
      'authMessage': "Iniciando autenticando...",
    });

    _showTOTPDialog();
  }

  void _startEmergencyMode(String relayType) {
    if (!_deviceService.currentState.isConnected) {
      _showErrorDialog("Dispositivo no conectado");
      return;
    }

    _deviceService.partialUpdate({
      'isAuthenticating': false,
      'isEmergencyModeActive': true,
      'authMessage':
          "Modo emergencia ($relayType) activado - Generando código...",
      'currentEmergencyRelayType': relayType,
    });

    //_showEmergencyTOTPDialogWithNotifications();

    _commandService.sendCommand("GET_UNIX_TIME", "");

    _startReferenceUpdateTimer();

    Timer.periodic(Duration(seconds: 2), (timer) {
      if (!_deviceService.currentState.isEmergencyModeActive ||
          _deviceService.currentState.currentUnixTime.isNotEmpty) {
        timer.cancel();
        return;
      }
      _commandService.sendCommand("GET_UNIX_TIME", "");
    });
  }

/*   void _showEmergencyTOTPDialogWithNotifications() {
    if (_deviceService.currentState.isAuthenticating) return;

    _deviceService.partialUpdate({
      'isAuthenticating': true,
      'authMessage': "Esperando código de emergencia...",
    });

    final TextEditingController totpController = TextEditingController();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Color(0xFF1A1D3A),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          contentPadding: EdgeInsets.all(20),
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _deviceService.currentState.currentEmergencyRelayType ==
                        "BACKUP"
                    ? Icons.electrical_services
                    : Icons.emergency,
                color: _deviceService.currentState.currentEmergencyRelayType ==
                        "BACKUP"
                    ? Colors.red
                    : Colors.orange,
                size: 24,
              ),
              SizedBox(width: 8),
              Text(
                'Código de Emergencia',
                style: TextStyle(color: Colors.white, fontSize: 18),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Sección de códigos disponibles para emergencia
              _buildEmergencyTOTPCodesSection(),
              SizedBox(height: 20),
              Text(
                'Ingrese el código de 6 dígitos:',
                style: TextStyle(color: Colors.white70, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 15),
              TextField(
                controller: totpController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 4,
                ),
                decoration: InputDecoration(
                  counterText: "",
                  hintText: "123456",
                  hintStyle: TextStyle(color: Colors.white38),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: _deviceService
                                  .currentState.currentEmergencyRelayType ==
                              "BACKUP"
                          ? Colors.red
                          : Colors.orange,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: _deviceService
                                  .currentState.currentEmergencyRelayType ==
                              "BACKUP"
                          ? Colors.red
                          : Colors.orange,
                      width: 2,
                    ),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                totpController.clear();
                _deviceService.partialUpdate({
                  'isAuthenticating': false,
                  'authMessage': "Código cancelado",
                });
              },
              child: Text('Cancelar', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: () {
                String code = totpController.text.trim();
                if (code.length == 6 && RegExp(r'^[0-9]+$').hasMatch(code)) {
                  Navigator.of(context).pop();
                  totpController.clear();
                  _enviarCodigoEmergenciaFinal(code);
                } else {
                  _showErrorSnackbar(
                      "Código inválido. Debe tener 6 dígitos numéricos.");
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    _deviceService.currentState.currentEmergencyRelayType ==
                            "BACKUP"
                        ? Colors.red
                        : Colors.orange,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              child: Text('Enviar', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }
 */
  Widget _buildEmergencyTOTPCodesSection() {
    return StreamBuilder<List<TOTPNotification>>(
      stream: SupabaseService().getTOTPNotificationsStream(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return SizedBox(
            height: 40,
            child: Center(
              child: CircularProgressIndicator(
                  color:
                      _deviceService.currentState.currentEmergencyRelayType ==
                              "BACKUP"
                          ? Colors.red
                          : Colors.orange),
            ),
          );
        }

        if (snapshot.hasError) {
          return SizedBox.shrink();
        }

        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return SizedBox.shrink();
        }

        final notifications = snapshot.data!;

        return Container(
          width: double.infinity,
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _deviceService.currentState.currentEmergencyRelayType ==
                    "BACKUP"
                ? Colors.red.withOpacity(0.1)
                : Colors.orange.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _deviceService.currentState.currentEmergencyRelayType ==
                      "BACKUP"
                  ? Colors.red.withOpacity(0.3)
                  : Colors.orange.withOpacity(0.3),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.notifications,
                      color: _deviceService
                                  .currentState.currentEmergencyRelayType ==
                              "BACKUP"
                          ? Colors.red
                          : Colors.orange,
                      size: 16),
                  SizedBox(
                    width: 8,
                  ),
                  Text(
                    'Codigos Disponibles',
                    style: TextStyle(
                      color: _deviceService
                                  .currentState.currentEmergencyRelayType ==
                              "BACKUP"
                          ? Colors.red
                          : Colors.orange,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Spacer(),
                  Text(
                    '${notifications.length}',
                    style: TextStyle(
                      color: _deviceService
                                  .currentState.currentEmergencyRelayType ==
                              "BACKUP"
                          ? Colors.red
                          : Colors.orange,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 8),
              ...notifications.take(2).map(
                  (notification) => _buildEmergencyTOTPCodeItem(notification)),
              if (notifications.length > 2)
                TextButton(
                  onPressed: () => _showAllTOTPCodesDialog(notifications),
                  child: Text(
                    'Ver ${notifications.length - 2} más',
                    style: TextStyle(
                      color: _deviceService
                                  .currentState.currentEmergencyRelayType ==
                              "BACKUP"
                          ? Colors.red
                          : Colors.orange,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEmergencyTOTPCodeItem(TOTPNotification notification) {
    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: _deviceService.currentState.currentEmergencyRelayType == "BACKUP"
            ? Colors.red.withOpacity(0.05)
            : Colors.orange.withOpacity(0.05),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Orden: ${notification.workOrderNumber}',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                  ),
                ),
                Text(
                  notification.totpCode,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => _copyTOTPCode(notification.totpCode),
            icon: Icon(Icons.content_copy,
                color: _deviceService.currentState.currentEmergencyRelayType ==
                        "BACKUP"
                    ? Colors.red
                    : Colors.orange,
                size: 16),
          ),
        ],
      ),
    );
  }

  void _openDoor() {
    if (!_deviceService.currentState.isConnected ||
        !_deviceService.currentState.isAuthorized) {
      _showErrorDialog("Debe estar conectado y autorizado");
      return;
    }

    _commandService.sendCommand("DOOR_OPEN", "");
    _showSuccessSnackbar("Comando de apertura enviado");
  }

  void _requestStatus() {
    if (!_deviceService.currentState.isConnected) {
      _showErrorDialog("Dispositivo no conectado");
      return;
    }
    _commandService.sendCommand("GET_STATUS", "");
  }

  void _sendPing() {
    if (!_deviceService.currentState.isConnected) {
      _showErrorDialog("Dispositivo no conectado");
      return;
    }
    _commandService.sendCommand("PING", "test");
  }

  void _getGpsStatus() {
    if (!_deviceService.currentState.isConnected) {
      _showErrorDialog("Dispositivo no conectado");
      return;
    }
    _commandService.sendCommand("GET_GPS_STATUS", "");
  }

  void _sendPhoneTimeToESP32() {
    if (!_deviceService.currentState.isConnected) {
      print("No se puede enviar tiempo - dispositivo no conectado");
      return;
    }

    try {
      DateTime now = DateTime.now().toUtc();
      int unixTimestamp = (now.millisecondsSinceEpoch / 1000).round();

      _commandService.sendCommand("SET_PHONE_TIME", unixTimestamp.toString());

      _deviceService.partialUpdate({
        'lastPhoneTimeSync': DateTime.now(),
        'isRequestingPhoneTime': false,
      });

      print(
          "📱 Tiempo enviado a ESP32: $unixTimestamp (${now.toIso8601String()})");
      _showSuccessSnackbar("Tiempo sincronizado con CAJA MANTIS");
    } catch (e) {
      print("Error enviando tiempo a ESP32: $e");
      _showErrorSnackbar("Error sincronizando tiempo");
    }
  }

  void _showTOTPDialog() {
    final TextEditingController totpController = TextEditingController();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Color(0xFF1A1D3A),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.security, color: Colors.cyan, size: 30),
              SizedBox(width: 10),
              Text('Código TOTP',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Sección de códigos disponibles
              _buildTOTPCodesSection(),
              SizedBox(height: 20),
              Text(
                'Ingrese el código de 6 dígitos generado por su aplicación autenticadora',
                style: TextStyle(color: Colors.white70),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 20),
              TextField(
                controller: totpController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 8,
                ),
                decoration: InputDecoration(
                  counterText: "",
                  hintText: '123456',
                  hintStyle: TextStyle(color: Colors.white38),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: Colors.cyan),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: Colors.cyan, width: 2),
                  ),
                  prefixIcon: Icon(Icons.lock, color: Colors.cyan),
                ),
              ),
              SizedBox(height: 10),
              Text(
                'El código cambia cada 30 segundos',
                style: TextStyle(color: Colors.white54, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                totpController.clear();
                _deviceService.partialUpdate({
                  'isAuthenticating': false,
                  'authMessage': "Autenticación cancelada",
                });
              },
              child: Text('Cancelar', style: TextStyle(color: Colors.red)),
            ),
            ElevatedButton(
              onPressed: () {
                String code = totpController.text.trim();
                if (code.length == 6 && RegExp(r'^[0-9]+$').hasMatch(code)) {
                  Navigator.of(context).pop();
                  totpController.clear();
                  _enviarCodigoTOTP(code);
                } else {
                  _showErrorSnackbar(
                      "Código inválido. Debe tener 6 dígitos numéricos");
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.cyan,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: Text('Autenticar', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTOTPCodesSection() {
    return StreamBuilder<List<TOTPNotification>>(
        stream: SupabaseService().getTOTPNotificationsStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return SizedBox(
              height: 40,
              child: Center(
                child: CircularProgressIndicator(color: Colors.cyan),
              ),
            );
          }

          if (snapshot.hasError) {
            return SizedBox.shrink();
          }

          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return SizedBox.shrink();
          }

          final notifications = snapshot.data!;

          return Container(
            width: double.infinity,
            padding: EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.blue.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.blue.withOpacity(0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.notifications, color: Colors.blue, size: 16),
                    SizedBox(
                      width: 8,
                    ),
                    Text('Codigos Disponibles',
                        style: TextStyle(
                            color: Colors.blue,
                            fontSize: 14,
                            fontWeight: FontWeight.bold)),
                    Spacer(),
                    Text(
                      '${notifications.length}',
                      style: TextStyle(
                        color: Colors.blue,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                SizedBox(
                  height: 8,
                ),
                ...notifications
                    .take(2)
                    .map((notification) => _buildTOTPCodeItem(notification)),
                if (notifications.length > 2)
                  TextButton(
                      onPressed: () => _showAllTOTPCodesDialog(notifications),
                      child: Text(
                        'Ver ${notifications.length - 2} mas',
                        style: TextStyle(color: Colors.blue, fontSize: 12),
                      ))
              ],
            ),
          );
        });
  }

  Widget _buildTOTPCodeItem(TOTPNotification notification) {
    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.blue.withOpacity(0.05),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Orden: ${notification.workOrderNumber}',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                  ),
                ),
                Text(
                  notification.totpCode,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => _copyTOTPCode(notification.totpCode),
            icon: Icon(Icons.content_copy, color: Colors.blue, size: 16),
          ),
        ],
      ),
    );
  }

  void _showAllTOTPCodesDialog(List<TOTPNotification> notifications) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Color(0xFF1A1D3A),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.notifications, color: Colors.blue, size: 30),
              SizedBox(width: 10),
              Text('Todos los Códigos',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Container(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: notifications.length,
              itemBuilder: (context, index) {
                final notification = notifications[index];
                return _buildTOTPNotificationDialogItem(notification);
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('Cerrar', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                SupabaseService().markAllNotificationsAsRead();
                _showSuccessSnackbar('Todos los códigos marcados como leídos');
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: Text('Marcar todos como leídos',
                  style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  void _enviarCodigoTOTP(String codigo) {
    _deviceService.partialUpdate({
      'authMessage': "Validando codigo...",
    });
    _commandService.sendCommand("TOTP_AUTH", codigo);
  }

  void _showEmergencyTOTPDialog() {
    if (_deviceService.currentState.isAuthenticating) return;

    _deviceService.partialUpdate({
      'isAuthenticating': true,
      'authMessage': "Esperando codigo...",
    });

    final TextEditingController totpController = TextEditingController();
    showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) {
          return AlertDialog(
            backgroundColor: Color(0xFF1A1D3A),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            contentPadding: EdgeInsets.all(20),
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _deviceService.currentState.currentEmergencyRelayType ==
                          "BACKUP"
                      ? Icons.electrical_services
                      : Icons.emergency,
                  color:
                      _deviceService.currentState.currentEmergencyRelayType ==
                              "BACKUP"
                          ? Colors.red
                          : Colors.orange,
                  size: 24,
                ),
                SizedBox(
                  width: 8,
                ),
                Text(
                  'Codigo de Emergencia',
                  style: TextStyle(color: Colors.white, fontSize: 18),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildEmergencyTOTPCodesSection(),
                SizedBox(
                  height: 20,
                ),
                Text(
                  'Ingrese el codigo de 6 digitos:',
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                  textAlign: TextAlign.center,
                ),
                SizedBox(
                  height: 15,
                ),
                TextField(
                  controller: totpController,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 4,
                  ),
                  decoration: InputDecoration(
                    counterText: "",
                    hintText: "123456",
                    hintStyle: TextStyle(color: Colors.white38),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                          color: _deviceService
                                      .currentState.currentEmergencyRelayType ==
                                  "BACKUP"
                              ? Colors.red
                              : Colors.orange),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                        color: _deviceService
                                    .currentState.currentEmergencyRelayType ==
                                "BACKUP"
                            ? Colors.red
                            : Colors.orange,
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  totpController.clear();
                  _deviceService.partialUpdate({
                    'isAuthenticating': false,
                    'authMessage': "Codigo cancelado",
                  });
                },
                child: Text('Cancelar', style: TextStyle(color: Colors.grey)),
              ),
              ElevatedButton(
                onPressed: () {
                  String code = totpController.text.trim();
                  if (code.length == 6 && RegExp(r'^[0-9]+$').hasMatch(code)) {
                    Navigator.of(context).pop();
                    totpController.clear();
                    _enviarCodigoEmergenciaFinal(code);
                  } else {
                    _showErrorSnackbar(
                        "Codigo invalido. Debe tener 6 digitos numericos.");
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      _deviceService.currentState.currentEmergencyRelayType ==
                              "BACKUP"
                          ? Colors.red
                          : Colors.orange,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                child: Text(
                  'Enviar',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          );
        });
  }

  void _enviarCodigoEmergenciaFinal(String codigo) {
    _deviceService.partialUpdate({
      'authMessage': "Validando codigo de emergencia...",
    });

    String command =
        _deviceService.currentState.currentEmergencyRelayType == "BACKUP"
            ? "EMERGENCY_RELAY_AUTH"
            : "EMERGENCY_RELAY_AUTH";
    _commandService.sendCommand(command, codigo);
  }

  // ==================== MÉTODOS FALTANTES PARA LIMPIEZA ====================

  void _stopPhoneTimeSync() {
    _deviceService.stopPhoneTimeSync();
  }

  Future<void> _limpiarEstadoCompleto() async {
    try {
      // Cancelar todos los timers a través del DeviceService
      _deviceService.dispose();

      // Detener cualquier escaneo activo
      try {
        await FlutterBluePlus.stopScan();
      } catch (e) {
        print("⚠️ Error deteniendo escaneo: $e");
      }

      // Limpiar variables de estado
      _deviceService.updateState(DeviceState());

      _showSuccessSnackbar("Estado limpiado correctamente");
    } catch (e) {
      _showErrorDialog("Error limpiando estado: $e");
    }
  }

  void _stopEmergencyMode() {
    _deviceService.partialUpdate({
      'isEmergencyModeActive': false,
      'emergencyTimeCode': "",
    });
    _deviceService.currentState.referenceUpdateTimer?.cancel();
    _deviceService.partialUpdate({'referenceUpdateProgress': 0});
    _deviceService.currentState.emergencyTimeTimer?.cancel();
    _showSuccessSnackbar("Modo de emergencia desactivado");
  }

// ==================== MÉTODOS FALTANTES PARA DIÁLOGOS DE SESIÓN ====================

  void _showSessionWarningDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Color(0xFF1A1D3A),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.timer, color: Colors.orange, size: 30),
              SizedBox(width: 10),
              Text(
                'Sesión por Expirar',
                style: TextStyle(
                    color: Colors.orange, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.warning_amber, color: Colors.orange, size: 60),
              SizedBox(height: 15),
              Text(
                'Su sesión expirará en ${_sessionService.warningTimeMinutes} minutos por inactividad.',
                style: TextStyle(color: Colors.white70, fontSize: 16),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 10),
              Text(
                '¿Desea extender la sesión?',
                style:
                    TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                // No hacer nada, dejar que expire
              },
              child: Text('Dejar Expirar', style: TextStyle(color: Colors.red)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                _extendSession();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: Text('Extender Sesión',
                  style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  void _autoCloseSession() {
    _showSessionExpiredDialog();
    Timer(Duration(seconds: 3), () async {
      await _cerrarSesionCompleta();
    });
  }

  void _showSessionExpiredDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Color(0xFF1A1D3A),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.timer_off, color: Colors.red, size: 30),
              SizedBox(width: 10),
              Text(
                'Sesión Expirada',
                style:
                    TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_clock, color: Colors.red, size: 60),
              SizedBox(height: 15),
              Text(
                'Su sesión ha expirado por inactividad después de ${_sessionService.sessionTimeoutMinutes} minutos.',
                style: TextStyle(color: Colors.white70, fontSize: 16),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 10),
              Text(
                'La sesión se cerrará automáticamente por seguridad.',
                style: TextStyle(
                    color: Colors.red[300], fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () async {
                Navigator.of(context).pop();
                await _cerrarSesionCompleta();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: Text('Entendido', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  void _cerrarSesion() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Color(0xFF1A1D3A),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            'Cerrar Sesión',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          content: Text(
            '¿Está seguro que desea cerrar la sesión actual?',
            style: TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('Cancelar', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(context).pop();
                await _cerrarSesionCompleta();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child:
                  Text('Cerrar Sesión', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  Future<void> _logoutOperatorAndGoToLogin() async {
    try {
      await SupabaseService().logout();

      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen(sessionExpired: true,)),
          (Route<dynamic> route) => false,
        );
      }
    } catch (_) {
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen(sessionExpired: true)),
        (route) => false,
      );
    }
  }

  Future<void> _cerrarSesionCompleta() async {
    try {
      _stopHeartbeat();
      _stopSessionTimeout();
      _stopEmergencyMode();
      _stopPhoneTimeSync();
      _deviceService.dispose();
      _deviceService.partialUpdate({
        'isAuthorized': false,
        'isAuthenticating': false,
        'isEmergencyModeActive': false,
        'authMessage': "Sesión cerrada",
        'connectionStatus': "Desconectado",
      });

      if (_deviceService.currentState.connectedDevice != null &&
          _deviceService.currentState.isConnected) {
        try {
          _commandService.sendCommand("LOGOUT", "");
          await Future.delayed(Duration(milliseconds: 200));
          await _deviceService.currentState.connectedDevice!.disconnect();
        } catch (e) {
          print("No se pudo enviar comando LOGOUT: $e");
        }
        // await _deviceService.currentState.connectedDevice!.disconnect();
      }

      try {
        await FlutterBluePlus.stopScan();
      } catch (e) {
        print("Error deteniendo escaneo BLE: $e");
      }

      await SupabaseService().logout();

      await _limpiarEstadoCompleto();
      _showSuccessSnackbar("Sesión cerrada correctamente");

      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (Route<dynamic> route) => false,
        );
      }
    } catch (e) {
      _showErrorDialog("Error al cerrar sesión: $e");

      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const LoginScreen()),
            (Route<dynamic> route) => false);
      }
    }
  }

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Color(0xFF1A1D3A),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error, color: Colors.red, size: 60),
              SizedBox(height: 20),
              Text(
                'Error',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 10),
              Text(
                message,
                style: TextStyle(color: Colors.white70),
                textAlign: TextAlign.center,
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: Text('OK', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Color(0xFF1A1D3A),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_circle, color: Colors.green, size: 60),
              SizedBox(height: 20),
              Text(
                'Acceso Autorizado',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: Text('OK', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cleanupTimer?.cancel();
    _pulseController.dispose();
    _deviceService.dispose();
    _sessionService.dispose();
    _commandService.dispose();
    _codeController.dispose();
    super.dispose();
  }
}

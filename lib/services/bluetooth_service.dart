import 'dart:async';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

class BluetoothService {
  static final BluetoothService _instance = BluetoothService._internal();
  factory BluetoothService() => _instance;
  BluetoothService._internal();

  final String serviceUUID = "6E400001-B5A3-F393-E0A9-E50E24DCCA9E";
  final String rxCharacteristicUUID = "6E400002-B5A3-F393-E0A9-E50E24DCCA9E";
  final String txCharacteristicUUID = "6E400003-B5A3-F393-E0A9-E50E24DCCA9E";

  StreamSubscription? _scanSubscription;
  Timer? _scanTimer;
  Timer? _reconnectTimer;

  get uuid => null;

  get characteristics => null;

  Future<bool> requestBluetoothPermissions() async {
    List<Permission> permissions = [
      Permission.bluetooth,
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
      Permission.bluetoothAdvertise,
      Permission.location
    ];

    Map<Permission, PermissionStatus> statuses = await permissions.request();

    bool bluetoothGranted = statuses[Permission.bluetooth]?.isGranted ?? false;
    bool connectGranted = statuses[Permission.bluetoothConnect]?.isGranted ?? false;
    bool scanGranted = statuses[Permission.bluetoothScan]?.isGranted ?? false;
    bool locationGranted = statuses[Permission.location]?.isGranted ?? false;

    return (bluetoothGranted || connectGranted) && scanGranted && locationGranted;
  }

  Future<bool> enableBluetoothIfNeeded() async {
    BluetoothAdapterState currentState = await FlutterBluePlus.adapterState.first;

    if (currentState == BluetoothAdapterState.on) {
      return true;
    }

    try {
      if (await FlutterBluePlus.isSupported == false) {
        return false;
      }

      await FlutterBluePlus.turnOn();

      await for (BluetoothAdapterState state in FlutterBluePlus.adapterState) {
        if (state == BluetoothAdapterState.on) return true;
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

  Future<bool> isBluetoothAvailable() async {
    return await FlutterBluePlus.isSupported;
  }

  Future<bool> isBluetoothOn() async {
    return await FlutterBluePlus.adapterState.first == BluetoothAdapterState.on;
  }

  Future<void> startScan({
    Duration timeout = const Duration(seconds: 15),
    required Function(ScanResult) onDeviceFound,
    required Function() onScanComplete,
  }) async {
    await stopScan();

    await FlutterBluePlus.startScan(
      timeout: timeout,
      androidUsesFineLocation: false,
    );

    _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
      for (ScanResult result in results) {
        String deviceName = result.device.platformName;
        if (deviceName == "CAJA MANTIS" ||
            deviceName.contains("CAJA") ||
            deviceName.contains("MANTIS") ||
            deviceName == "ESP32_Gateway" ||
            deviceName.contains("ESP32") ||
            deviceName.contains("Gateway")) {
          onDeviceFound(result);
          return;
        }
      }
    });

    _scanTimer = Timer(timeout, () async {
      await stopScan();
      onScanComplete();
    });
  }

  Future<void> stopScan() async {
    _scanSubscription?.cancel();
    _scanTimer?.cancel();
    await FlutterBluePlus.stopScan();
  }

  Future<BluetoothDevice?> connectToDevice(
    BluetoothDevice device, {
    required Function() onConnected,
    required Function() onDisconnected,
  }) async {
    try {
      await device.connect(timeout: Duration(seconds: 10));

      device.connectionState.listen((BluetoothConnectionState state) {
        if (state == BluetoothConnectionState.disconnected) {
          onDisconnected();
        }
      });

      onConnected();
      return device;
    } catch (e) {
      return null;
    }
  }

  Future<Map<String, BluetoothCharacteristic>?> discoverServices(
    BluetoothDevice device,
  ) async {
    try {
      List<BluetoothService> services = (await device.discoverServices()).cast<BluetoothService>();

      BluetoothCharacteristic? txChar;
      BluetoothCharacteristic? rxChar;

      for (BluetoothService service in services) {
        if (service.uuid.toString().toUpperCase() == serviceUUID.toUpperCase()) {
          for (BluetoothCharacteristic characteristic in service.characteristics) {
            final String uuid = characteristic.uuid.toString().toUpperCase();
            if (uuid == txCharacteristicUUID.toUpperCase()) {
              txChar = characteristic;
              // No configurar notify aquí, se hace en MainScreen
            }
            if (uuid == rxCharacteristicUUID.toUpperCase()) {
              rxChar = characteristic;
            }
          }
          break;
        }
      }

      if (txChar != null && rxChar != null) {
        return {'tx': txChar, 'rx': rxChar};
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  void dispose() {
    _scanSubscription?.cancel();
    _scanTimer?.cancel();
    _reconnectTimer?.cancel();
  }
}


import 'dart:ui';

class AppConstants {
  // Colores
  static const primaryBackgroundColor = Color(0xFF0A0E27);
  static const dialogBackgroundColor = Color(0xFF1A1D3A);
  
  // UUIDs de Bluetooth
  static const serviceUUID = "6E400001-B5A3-F393-E0A9-E50E24DCCA9E";
  static const rxCharacteristicUUID = "6E400002-B5A3-F393-E0A9-E50E24DCCA9E";
  static const txCharacteristicUUID = "6E400003-B5A3-F393-E0A9-E50E24DCCA9E";
  
  // Tiempos
  static const sessionTimeoutMinutes = 15;
  static const warningTimeMinutes = 2;
  static const heartbeatInterval = Duration(seconds: 30);
  static const statusUpdateInterval = Duration(seconds: 10);
  
  // Textos
  static const appTitle = 'Mantis Control';
  static const splashTitle = 'MANTIS';
  static const splashSubtitle = 'Control Center';
}
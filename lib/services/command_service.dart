import 'dart:convert';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

class CommandService {
  BluetoothCharacteristic? _rxCharacteristic;
  
  Function(String command, String data)? onSessionReset;

  void setupCharacteristics({
    required BluetoothCharacteristic tx,
    required BluetoothCharacteristic rx,
  }) {
    _rxCharacteristic = rx;
  }

  void sendCommand(String command, String data) {
    if (_rxCharacteristic == null) {
      throw Exception("Característica RX no disponible");
    }

    String message = "$command:$data";
    
    if (onSessionReset != null) {
      List<String> automaticCommands = ["PING", "GET_STATUS"];
      if (!automaticCommands.contains(command)) {
        onSessionReset!(command, data);
      }
    }

    try {
      List<int> bytes = utf8.encode(message);

      if (bytes.length > 500) {
        message = message.substring(0, 400);
        bytes = utf8.encode(message);
      }

      _rxCharacteristic!.write(bytes);
    } catch (e) {
      throw Exception("Error enviando comando: $e");
    }
  }

  void dispose() {
    _rxCharacteristic = null;
  }
}
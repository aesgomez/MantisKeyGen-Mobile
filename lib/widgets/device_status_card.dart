import 'package:flutter/material.dart';
import '../models/device_state.dart';

class DeviceStatusCard extends StatelessWidget {
  final DeviceState deviceState;

  const DeviceStatusCard({Key? key, required this.deviceState}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color(0xFF1A1D3A),
            Color(0xFF2D3748),
          ],
        ),
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 10,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline, color: Colors.cyan, size: 24),
              SizedBox(width: 10),
              Text(
                'Estado del Dispositivo',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          SizedBox(height: 20),
          if (deviceState.deviceIdFromESP.isNotEmpty) ...[
            _buildDeviceIdCard(),
            SizedBox(height: 20),
          ],
          if (deviceState.deviceStatus.isNotEmpty) ...[
            _buildDetailedStatus(),
          ] else ...[
            _buildLoadingStatus(),
          ],
        ],
      ),
    );
  }

  Widget _buildDeviceIdCard() {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.cyan.withOpacity(0.2),
            Colors.blue.withOpacity(0.2),
          ],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.cyan.withOpacity(0.5), width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.cyan.withOpacity(0.3),
            blurRadius: 8,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.fingerprint, color: Colors.cyan, size: 28),
              SizedBox(width: 10),
              Text(
                'ID DISPOSITIVO',
                style: TextStyle(
                  color: Colors.cyan,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                ),
              ),
            ],
          ),
          SizedBox(height: 12),
          Container(
            padding: EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.4),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.cyan.withOpacity(0.3)),
            ),
            child: Text(
              deviceState.deviceIdFromESP,
              style: TextStyle(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
                letterSpacing: 3,
              ),
            ),
          ),
          SizedBox(height: 8),
          Text(
            'CAJA MANTIS',
            style: TextStyle(
              color: Colors.cyan[300],
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailedStatus() {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.2),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Estado Detallado',
            style: TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 8),
          ..._buildStatusRows(),
        ],
      ),
    );
  }

  List<Widget> _buildStatusRows() {
    List<Widget> rows = [];
    List<String> statusLines = deviceState.deviceStatus.split('\n');

    for (String line in statusLines) {
      if (line.trim().isNotEmpty && line.contains(':')) {
        List<String> parts = line.split(':');
        if (parts.length >= 2) {
          String label = parts[0].trim();
          String value = parts.sublist(1).join(':').trim();
          if (label.toLowerCase().contains('id')) continue;

          Color valueColor = Colors.white70;
          IconData? icon;

          if (label.toLowerCase().contains('autorización')) {
            valueColor = value.contains('Autorizada') ? Colors.green : Colors.red;
            icon = value.contains('Autorizada') ? Icons.verified_user : Icons.block;
          } else if (label.toLowerCase().contains('puerta')) {
            valueColor = value.contains('ABIERTA') ? Colors.green : Colors.blue;
            icon = value.contains('ABIERTA') ? Icons.door_front_door : Icons.lock;
          } else if (label.toLowerCase().contains('alarma')) {
            valueColor = value.contains('ACTIVA') ? Colors.red : Colors.green;
            icon = value.contains('ACTIVA') ? Icons.warning : Icons.security;
          } else if (label.toLowerCase().contains('gps')) {
            valueColor = value.contains('Válido') ? Colors.green : Colors.orange;
            icon = value.contains('Válido') ? Icons.gps_fixed : Icons.gps_off;
          } else if (label.toLowerCase().contains('modo')) {
            valueColor = Colors.cyan;
            icon = Icons.settings;
          }

          rows.add(
            Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, color: valueColor, size: 16),
                    SizedBox(width: 8),
                  ],
                  Text(
                    "$label: ",
                    style: TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      value,
                      style: TextStyle(
                        color: valueColor,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
      }
    }

    return rows;
  }

  Widget _buildLoadingStatus() {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.orange.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.orange.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(Colors.orange),
            ),
          ),
          SizedBox(width: 12),
          Text(
            'Obteniendo información del dispositivo...',
            style: TextStyle(
              color: Colors.orange,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
import 'package:flutter/material.dart';
import '../models/device_state.dart';

class ControlButtons extends StatelessWidget {
  final DeviceState deviceState;
  final VoidCallback onScanDevices;
  final VoidCallback onNormalAuth;
  final Function(String) onEmergencyAuth;
  final VoidCallback onOpenDoor;
  final VoidCallback onGetStatus;
  final VoidCallback onSendPing;
  final VoidCallback onLogout;
  final VoidCallback onGetGpsStatus;

  const ControlButtons({
    Key? key,
    required this.deviceState,
    required this.onScanDevices,
    required this.onNormalAuth,
    required this.onEmergencyAuth,
    required this.onOpenDoor,
    required this.onGetStatus,
    required this.onSendPing,
    required this.onLogout,
    required this.onGetGpsStatus,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (!deviceState.isConnected)
          _buildActionButton(
            'Buscar CAJA MANTIS',
            Icons.search,
            Colors.cyan,
            deviceState.isScanning ? null : onScanDevices,
            isLoading: deviceState.isScanning,
          ),

        if (deviceState.isConnected && !deviceState.isAuthorized) ...[
          _buildActionButton(
            'Acceso Normal',
            Icons.security,
            Colors.green,
            deviceState.isAuthenticating ? null : onNormalAuth,
            isLoading: deviceState.isAuthenticating,
          ),
          SizedBox(height: 10),
          _buildActionButton(
            'Emergencia (Relé Principal)',
            Icons.emergency,
            Colors.orange,
            deviceState.isAuthenticating ? null : () => onEmergencyAuth("PRINCIPAL"),
            isLoading: deviceState.isAuthenticating,
          ),
          SizedBox(height: 10),
          _buildActionButton(
            'Emergencia Relé (Relé Backup)',
            Icons.electrical_services,
            Colors.red,
            deviceState.isAuthenticating ? null : () => onEmergencyAuth("BACKUP"),
            isLoading: deviceState.isAuthenticating,
          ),
        ],
        
        if (deviceState.isConnected) ...[
          if (deviceState.isAuthorized) ...[
            _buildActionButton('Cerrar Sesión', Icons.logout, Colors.red, onLogout),
            SizedBox(height: 15),
            _buildActionButton('Abrir Puerta', Icons.door_front_door, Colors.green, onOpenDoor),
            SizedBox(height: 15),
          ],
          Row(
            children: [
              Expanded(
                child: _buildActionButton('Ping', Icons.network_ping, Colors.blue, onSendPing),
              ),
              SizedBox(width: 15),
              Expanded(
                child: _buildActionButton('Estado', Icons.refresh, Colors.purple, onGetStatus),
              ),
            ],
          ),
          if (deviceState.isAuthorized) ...[
            SizedBox(height: 15),
            _buildActionButton('Estado del Sistema', Icons.gps_fixed, Colors.indigo, onGetGpsStatus),
          ],
        ],
      ],
    );
  }

  Widget _buildActionButton(
    String text,
    IconData icon,
    Color color,
    VoidCallback? onPressed, {
    bool isLoading = false,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 55,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          elevation: 5,
        ),
        child: isLoading
            ? SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  strokeWidth: 2,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: Colors.white, size: 20),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      text,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
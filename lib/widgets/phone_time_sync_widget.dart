import 'package:flutter/material.dart';
import '../models/device_state.dart';

class PhoneTimeSyncWidget extends StatelessWidget {
  final DeviceState deviceState;
  final VoidCallback onSyncTime;
  final bool isRequestingPhoneTime;

  const PhoneTimeSyncWidget({
    Key? key,
    required this.deviceState,
    required this.onSyncTime,
    required this.isRequestingPhoneTime,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (!deviceState.isConnected || deviceState.isGpsValid) return SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(12),
      margin: EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.blue.withOpacity(0.1),
            Colors.indigo.withOpacity(0.1),
          ],
        ),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.blue.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.smartphone, color: Colors.blue, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Sincronización',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
              if (deviceState.isPhoneTimeSynced)
                Icon(Icons.check_circle, color: Colors.green, size: 16),
            ],
          ),
          SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                deviceState.isPhoneTimeSynced ? 'Tiempo sincronizado' : 'GPS no disponible',
                style: TextStyle(
                  color: deviceState.isPhoneTimeSynced ? Colors.green : Colors.orange,
                  fontSize: 12,
                ),
              ),
              if (deviceState.lastPhoneTimeSync != null)
                Text(
                  'Hace ${DateTime.now().difference(deviceState.lastPhoneTimeSync!).inMinutes}m',
                  style: TextStyle(color: Colors.blue, fontSize: 11),
                ),
            ],
          ),
          SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 32,
            child: ElevatedButton.icon(
              onPressed: isRequestingPhoneTime ? null : onSyncTime,
              icon: isRequestingPhoneTime
                  ? SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : Icon(Icons.sync, size: 16),
              label: Text(
                isRequestingPhoneTime ? 'Sincronizando...' : 'Sincronizar Ahora',
                style: TextStyle(fontSize: 11),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
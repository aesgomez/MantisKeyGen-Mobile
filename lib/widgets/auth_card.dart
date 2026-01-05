import 'package:flutter/material.dart';
import '../models/device_state.dart';

class AuthCard extends StatelessWidget {
  final DeviceState deviceState;

  const AuthCard({Key? key, required this.deviceState}) : super(key: key);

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
              Icon(
                deviceState.isAuthenticating ? Icons.lock_clock : Icons.security,
                color: deviceState.isAuthenticating ? Colors.orange : Colors.green,
                size: 24,
              ),
              SizedBox(width: 10),
              Text(
                'Autenticación',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          SizedBox(height: 15),
          Text(
            deviceState.authMessage.isEmpty ? "Listo para autenticar" : deviceState.authMessage,
            style: TextStyle(
              fontSize: 14,
              color: Colors.white70,
            ),
          ),
          if (deviceState.isAuthenticating) ...[
            SizedBox(height: 15),
            LinearProgressIndicator(
              backgroundColor: Colors.white24,
              valueColor: AlwaysStoppedAnimation<Color>(Colors.orange),
            ),
          ],
        ],
      ),
    );
  }
}
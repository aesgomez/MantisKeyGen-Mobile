import 'package:flutter/material.dart';
import '../models/device_state.dart';

class SessionStatusWidget extends StatelessWidget {
  final DeviceState deviceState;
  final Function onExtendSession;

  const SessionStatusWidget({
    Key? key,
    required this.deviceState,
    required this.onExtendSession,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (!deviceState.isAuthorized) return SizedBox.shrink();

    Map<String, dynamic> sessionInfo = _getDetailedSessionInfo(deviceState);

    if (!sessionInfo['active']) return SizedBox.shrink();

    String timeRemaining = _getSessionTimeRemaining(deviceState);
    bool isExpiringSoon = sessionInfo['isExpiringSoon'];
    double percentage = sessionInfo['percentage'];
    int remainingSeconds = sessionInfo['timeRemaining'];

    Color statusColor;
    if (remainingSeconds <= 120) {
      statusColor = Colors.red;
    } else if (remainingSeconds <= 300) {
      statusColor = Colors.orange;
    } else {
      statusColor = Colors.green;
    }

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(12),
      margin: EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: statusColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: statusColor.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                isExpiringSoon ? Icons.timer : Icons.timer_outlined,
                color: statusColor,
                size: 20,
              ),
              SizedBox(width: 8),
              Text(
                'Sesión: $timeRemaining',
                style: TextStyle(
                  color: statusColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              Spacer(),
              if (isExpiringSoon)
                TextButton(
                  onPressed: () => onExtendSession(),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  ),
                  child: Text(
                    'Extender',
                    style: TextStyle(color: statusColor, fontSize: 12),
                  ),
                ),
            ],
          ),
          SizedBox(height: 8),
          LinearProgressIndicator(
            value: percentage,
            backgroundColor: Colors.grey.withOpacity(0.3),
            valueColor: AlwaysStoppedAnimation<Color>(statusColor),
            minHeight: 4,
          ),
          SizedBox(height: 4),
          Text(
            'Tiempo restante de ${deviceState.sessionTimeoutMinutes} minutos',
            style: TextStyle(
              color: statusColor.withOpacity(0.7),
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  String _getSessionTimeRemaining(DeviceState deviceState) {
    if (!deviceState.isAuthorized || deviceState.lastActivityTime == null) return "";

    DateTime now = DateTime.now();
    int elapsedSeconds = now.difference(deviceState.lastActivityTime!).inSeconds;
    int remainingSeconds = (deviceState.sessionTimeoutMinutes * 60) - elapsedSeconds;

    if (remainingSeconds <= 0) {
      return "Expirada";
    }

    int minutes = remainingSeconds ~/ 60;
    int seconds = remainingSeconds % 60;

    return "${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}";
  }

  Map<String, dynamic> _getDetailedSessionInfo(DeviceState deviceState) {
    if (!deviceState.isAuthorized || deviceState.lastActivityTime == null) {
      return {
        'active': false,
        'timeRemaining': 0,
        'isExpiringSoon': false,
        'lastActivity': null,
        'percentage': 0.0,
      };
    }

    DateTime now = DateTime.now();
    int elapsedSeconds = now.difference(deviceState.lastActivityTime!).inSeconds;
    int totalSeconds = deviceState.sessionTimeoutMinutes * 60;
    int remainingSeconds = totalSeconds - elapsedSeconds;
    bool isExpiringSoon = elapsedSeconds >= ((deviceState.sessionTimeoutMinutes - deviceState.warningTimeMinutes) * 60);
    double percentage = (remainingSeconds / totalSeconds).clamp(0.0, 1.0);

    return {
      'active': true,
      'timeRemaining': remainingSeconds > 0 ? remainingSeconds : 0,
      'isExpiringSoon': isExpiringSoon,
      'lastActivity': deviceState.lastActivityTime,
      'elapsedSeconds': elapsedSeconds,
      'totalSeconds': totalSeconds,
      'percentage': percentage,
    };
  }
}
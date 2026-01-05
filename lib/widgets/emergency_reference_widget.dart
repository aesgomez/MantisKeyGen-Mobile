import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/device_state.dart';

class EmergencyReferenceWidget extends StatelessWidget {
  final DeviceState deviceState;
  final Function() onShowEmergencyDialog;
  final Function() onStopEmergency;
  final Function() onRefreshTime;
  final Function() onCopyCode;

  const EmergencyReferenceWidget({
    Key? key,
    required this.deviceState,
    required this.onShowEmergencyDialog,
    required this.onStopEmergency,
    required this.onRefreshTime,
    required this.onCopyCode,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (!deviceState.isEmergencyModeActive) return SizedBox.shrink();

    String referenceNumber = _generateReferenceNumber(deviceState.currentUnixTime);
    double progressValue = deviceState.referenceUpdateProgress / 3600.0;

    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: 15),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.purple.withOpacity(0.2),
            Colors.indigo.withOpacity(0.2)
          ],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.purple.withOpacity(0.5), width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.purple.withOpacity(0.3),
            blurRadius: 10,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.all(15),
        child: Column(
          children: [
            Row(
              children: [
                Icon(Icons.numbers, color: Colors.purple, size: 24),
                SizedBox(width: 10),
                Text(
                  'Número de Referencia Activo',
                  style: TextStyle(
                      color: Colors.purple,
                      fontWeight: FontWeight.bold,
                      fontSize: 16),
                ),
              ],
            ),
            SizedBox(height: 15),
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.4),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.purple.withOpacity(0.3)),
              ),
              child: Column(
                children: [
                  Text(
                    'CÓDIGO DE REFERENCIA',
                    style: TextStyle(
                      color: Colors.purple[300],
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1,
                    ),
                  ),
                  SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Text(
                      referenceNumber,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                        letterSpacing: 2,
                      ),
                    ),
                  ),
                  SizedBox(height: 12),
                  Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Próxima actualización:',
                            style: TextStyle(
                              color: Colors.purple[200],
                              fontSize: 11,
                            ),
                          ),
                          Text(
                            '${((3600 - deviceState.referenceUpdateProgress) / 60).ceil()}m',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: progressValue,
                        backgroundColor: Colors.purple.withOpacity(0.2),
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.purple),
                        minHeight: 6,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(height: 15),
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.purple.withOpacity(0.1),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.purple.withOpacity(0.2)),
              ),
              child: Column(
                children: [
                  Text(
                    'Este código se actualiza automáticamente cada hora',
                    style: TextStyle(
                      color: Colors.purple[200],
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            SizedBox(height: 15),
            Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: deviceState.isAuthenticating
                        ? null
                        : onShowEmergencyDialog,
                    icon: Icon(
                      deviceState.isAuthenticating ? Icons.hourglass_empty : Icons.security,
                      color: Colors.white,
                      size: 20,
                    ),
                    label: Text(
                      deviceState.isAuthenticating ? 'Autenticando...' : 'Ingresar Código',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: deviceState.currentEmergencyRelayType == "BACKUP"
                          ? Colors.red
                          : Colors.orange,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: referenceNumber));
                          onCopyCode();
                        },
                        icon: Icon(Icons.copy, color: Colors.white, size: 16),
                        label: Text('Copiar', style: TextStyle(fontSize: 11)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                          padding: EdgeInsets.symmetric(vertical: 8),
                        ),
                      ),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: onRefreshTime,
                        icon: Icon(Icons.refresh, color: Colors.white, size: 16),
                        label: Text('Actualizar', style: TextStyle(fontSize: 11)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                          padding: EdgeInsets.symmetric(vertical: 8),
                        ),
                      ),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: onStopEmergency,
                        icon: Icon(Icons.stop, color: Colors.white, size: 16),
                        label: Text('Detener', style: TextStyle(fontSize: 11)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.grey[600]!,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                          padding: EdgeInsets.symmetric(vertical: 8),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _generateReferenceNumber(String unixTime) {
    if (unixTime.isEmpty) {
      DateTime now = DateTime.now().toUtc();
      int phoneUnixTime = (now.millisecondsSinceEpoch / 1000).round();
      int hourlyTime = (phoneUnixTime ~/ 3600) * 3600;
      unixTime = hourlyTime.toString();
    }

    String digits = unixTime.replaceAll(RegExp(r'[^0-9]'), '');

    if (digits.length < 12) {
      digits = digits.padLeft(12, '0');
    }

    List<String> digitList = digits.split('');

    if (digitList.length >= 12) {
      String center1 = digitList[3];
      String center2 = digitList[4];
      String center3 = digitList[5];
      String center4 = digitList[6];
      String center5 = digitList[7];
      String center6 = digitList[8];

      digitList[3] = center6;
      digitList[4] = center5;
      digitList[5] = center4;
      digitList[6] = center3;
      digitList[7] = center2;
      digitList[8] = center1;
    }

    String modifiedDigits = digitList.join('');

    List<String> groups = [];
    for (int i = 0; i < modifiedDigits.length; i += 3) {
      int end = (i + 3 < modifiedDigits.length) ? i + 3 : modifiedDigits.length;
      groups.add(modifiedDigits.substring(i, end));
    }

    return groups.join('-');
  }
}
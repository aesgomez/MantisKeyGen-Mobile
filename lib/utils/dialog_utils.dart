import 'package:flutter/material.dart';

class DialogUtils {
  static final DialogUtils _instance = DialogUtils._internal();
  factory DialogUtils() => _instance;
  DialogUtils._internal();

  bool _isDialogOpen = false;
  String _currentDialogType = "";
  final Set<String> _activeDialogs = {};

  Future<void> _showDialogSafely({
    required BuildContext context,
    required String dialogType,
    required Widget Function() dialogBuilder,
    bool barrierDismissible = false,
  }) async {
    if (_activeDialogs.contains(dialogType)) {
      return;
    }

    if (_activeDialogs.length > 2) {
      _cleanupOldDialogs(context);
    }

    _activeDialogs.add(dialogType);

    try {
      await showDialog(
        context: context,
        barrierDismissible: barrierDismissible,
        builder: (BuildContext context) => dialogBuilder(),
      );
    } finally {
      _activeDialogs.remove(dialogType);
    }
  }

  void _cleanupOldDialogs(BuildContext context) {
    if (_activeDialogs.isNotEmpty) {
      Navigator.of(context, rootNavigator: true)
          .popUntil((route) => route.isFirst);
      _activeDialogs.clear();
    }
  }

  void closeAllDialogs(BuildContext context) {
    if (_isDialogOpen) {
      Navigator.of(context, rootNavigator: true).pop();
      _isDialogOpen = false;
      _currentDialogType = "";
    }
    _activeDialogs.clear();
  }

  Widget buildAlertDialog(
    BuildContext context, {
    required String title,
    required String content,
    required IconData icon,
    Color iconColor = Colors.blue,
    List<Widget>? actions,
    Color backgroundColor = const Color(0xFF1A1D3A),
  }) {
    return AlertDialog(
      backgroundColor: backgroundColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Icon(icon, color: iconColor, size: 30),
          SizedBox(
            width: 10,
          ),
          Text(
            title,
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ],
      ),
      content: Text(
        content,
        style: TextStyle(color: Colors.white70),
      ),
      actions: actions ??
          [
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
              ),
            ),
          ],
    );
  }

  Widget buildErrorDialog(BuildContext context, String message) {
    return buildAlertDialog(
      context,
      title: 'Error',
      content: message,
      icon: Icons.error,
      iconColor: Colors.red,
    );
  }

  Widget buildSuccessDialog(BuildContext context, String message) {
    return buildAlertDialog(
      context,
      title: 'Exito',
      content: message,
      icon: Icons.check_circle,
      iconColor: Colors.green,
    );
  }
}

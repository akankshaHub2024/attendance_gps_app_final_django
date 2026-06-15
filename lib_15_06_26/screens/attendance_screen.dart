import 'package:flutter/material.dart';
import '../services/location_service.dart';

class AttendanceScreen extends StatefulWidget {
  @override
  _AttendanceScreenState createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  String status = "Press button to mark attendance";
  final LocationService _locationService = LocationService();

  void markAttendance() async {
    try {
      var position = await _locationService.getCurrentLocation();
      setState(() {
        status = "Attendance Marked!\nLat: ${position.latitude}\nLng: ${position.longitude}";
      });
    } catch (e) {
      setState(() {
        status = "Error: $e";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("Attendance Tracker")),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(status, textAlign: TextAlign.center),
            SizedBox(height: 20),
            ElevatedButton(
              onPressed: markAttendance,
              child: Text("Mark Attendance"),
            )
          ],
        ),
      ),
    );
  }
}

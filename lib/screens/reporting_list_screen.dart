import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class ReportingListScreen extends StatefulWidget {
  final String mgrEmpcode;

  ReportingListScreen({required this.mgrEmpcode});

  @override
  _ReportingListScreenState createState() => _ReportingListScreenState();
}

class _ReportingListScreenState extends State<ReportingListScreen> {
  List employees = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    fetchEmployees();
  }

  Future<void> fetchEmployees() async {
    final url = Uri.parse("http://75.119.156.21:8002/auth/get_employees");

    try {
      final response = await http.post(
        url,
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"mgr": widget.mgrEmpcode}),
      );
      print("mgr id: ${widget.mgrEmpcode}");
      final data = jsonDecode(response.body);

      if (data["status"] == "success") {
        setState(() {
          employees = data["employees"];
          isLoading = false;
        });
      } else {
        setState(() {
          isLoading = false;
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(data["message"])));
      }
    } catch (e) {
      setState(() {
        isLoading = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Error: $e")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("Reporting List")),
      body: isLoading
          ? Center(child: CircularProgressIndicator())
          : employees.isEmpty
          ? Center(child: Text("No employees found"))
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text("Empcode")),
                  DataColumn(label: Text("Empname")),
                  DataColumn(label: Text("Email")),
                ],
                rows: employees.map((emp) {
                  return DataRow(
                    cells: [
                      DataCell(Text(emp['empcode'].toString())),
                      DataCell(Text(emp['empname'] ?? "")),
                      DataCell(Text(emp['mailid'] ?? "N/A")),
                    ],
                  );
                }).toList(),
              ),
            ),
    );
  }
}

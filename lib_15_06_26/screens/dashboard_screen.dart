import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:geolocator/geolocator.dart';
import '../widgets/report_section.dart';
import '../services/cache_service.dart';
import 'od_screen.dart';
import 'approvals_screen.dart';

class DashboardScreen extends StatefulWidget {
  final String empcode;
  final double latitude;
  final double longitude;
  final String empname;
  final String role; // 'employee' | 'reporting' | 'admin'

  const DashboardScreen({
    super.key,
    required this.empcode,
    required this.latitude,
    required this.longitude,
    required this.empname,
    this.role = 'employee',
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  // Station
  String? stationName;
  String? division;
  double? distance;
  bool isLoading = true;
  String? errorMsg;

  // Location
  double currentLat = 0.0;
  double currentLon = 0.0;
  bool isLocationLoading = true;

  // Punch
  String? punchInTime;
  String? punchOutTime;
  bool isPunching = false;
  bool isPunchedIn = false;
  bool isTodayStatusLoading = true;

  // Reports
  List<Map<String, dynamic>> reportData = [];
  bool isReportLoading = false;
  List<Map<String, dynamic>> teamMembers = [];
  String? selectedEmpcode;

  // Approvals badge
  int _totalPendingApprovals = 0;

  // Drawer scaffold key
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  VoidCallback? _dialogSetState;

  final String baseUrl = "http://75.119.156.21:8001/auth/";
  final String odBaseUrl = "http://75.119.156.21:8001/od/";

  @override
  void initState() {
    super.initState();
    _fetchCurrentLocation();
    fetchTodayPunchStatus();
    _fetchApprovalCount();
    _loadCachedProfile();
  }

  void _loadCachedProfile() {
    final cached = CacheService.getProfile();
    if (cached != null) {
      // Profile already cached from login
    }
  }

  Future<void> _fetchApprovalCount() async {
    try {
      final response = await http.post(
        Uri.parse("${odBaseUrl}pending_approvals_count/"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"empcode": widget.empcode}),
      );
      final data = jsonDecode(response.body);
      if (data['status'] == 'success' && mounted) {
        setState(() => _totalPendingApprovals = data['total'] ?? 0);
      }
    } catch (_) {}
  }

  Future<void> _fetchCurrentLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() => isLocationLoading = false);
        fetchStationInfo();
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever ||
          permission == LocationPermission.denied) {
        setState(() => isLocationLoading = false);
        fetchStationInfo();
        return;
      }

      Position position =
          await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.high,
          ).timeout(
            const Duration(seconds: 15),
            onTimeout: () => Position(
              latitude: 0.0,
              longitude: 0.0,
              timestamp: DateTime.now(),
              accuracy: 0,
              altitude: 0,
              heading: 0,
              speed: 0,
              speedAccuracy: 0,
              altitudeAccuracy: 0,
              headingAccuracy: 0,
            ),
          );

      setState(() {
        currentLat = position.latitude;
        currentLon = position.longitude;
        isLocationLoading = false;
      });
      fetchStationInfo();
    } catch (e) {
      setState(() => isLocationLoading = false);
      fetchStationInfo();
    }
  }

  Future<void> fetchStationInfo() async {
    setState(() => isLoading = true);
    try {
      final response = await http.post(
        Uri.parse("${baseUrl}get_station/"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"latitude": currentLat, "longitude": currentLon}),
      );
      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data["status"] == "success") {
        final d = data["data"];
        setState(() {
          stationName = d["station_name"];
          division = d["division"];
          distance = (d["distance"] as num).toDouble();
          isLoading = false;
        });
        // Cache station
        await CacheService.saveStation(
          stationName: stationName!,
          division: division!,
          distance: distance!,
        );
      } else {
        // Try cache
        final cached = CacheService.getStation();
        if (cached != null) {
          setState(() {
            stationName = cached['station_name'];
            division = cached['division'];
            distance = (cached['distance'] as num).toDouble();
            isLoading = false;
          });
        } else {
          setState(() {
            errorMsg = data["message"];
            isLoading = false;
          });
        }
      }
    } catch (e) {
      final cached = CacheService.getStation();
      if (cached != null) {
        setState(() {
          stationName = cached['station_name'];
          division = cached['division'];
          distance = (cached['distance'] as num).toDouble();
          isLoading = false;
        });
      } else {
        setState(() {
          errorMsg = "Failed to load station";
          isLoading = false;
        });
      }
    }
  }

  Future<void> fetchTeamMembers() async {
    try {
      final response = await http.post(
        Uri.parse("${baseUrl}get_team_members/"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"empcode": widget.empcode}),
      );
      if (response.statusCode != 200)
        throw Exception("HTTP ${response.statusCode}");
      final data = jsonDecode(response.body);
      if (data["status"] != "success")
        throw Exception(data["message"] ?? "API failed");
      final raw = data["data"];
      if (raw is! List) throw Exception("Invalid data format");
      final List<Map<String, dynamic>> fetched = raw.map<Map<String, dynamic>>((
        item,
      ) {
        final map = Map<String, dynamic>.from(item as Map);
        return {
          "value": map["value"]?.toString() ?? "",
          "label": map["label"]?.toString() ?? "",
        };
      }).toList();
      final selfCode = widget.empcode.toString();
      fetched.removeWhere((m) => m["value"].toString() == selfCode);
      fetched.insert(0, {
        "value": selfCode,
        "label": widget.empname.toString(),
      });
      final selected = fetched.isNotEmpty
          ? fetched.first["value"].toString()
          : null;
      setState(() {
        teamMembers = fetched;
        selectedEmpcode = selected;
        isReportLoading = true;
      });
      _dialogSetState?.call();
      if (selectedEmpcode != null) await fetchReportDataFor(selectedEmpcode!);
    } catch (e) {
      if (mounted) showMessage("Error: $e");
    }
  }

  Future<void> fetchReportDataFor(String empcode) async {
    setState(() => isReportLoading = true);
    _dialogSetState?.call();
    try {
      final response = await http.post(
        Uri.parse("${baseUrl}user_punch_master/"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"empcode": empcode}),
      );
      final data = jsonDecode(response.body);
      if (data["status"] == "success") {
        setState(
          () => reportData = List<Map<String, dynamic>>.from(data["data"]),
        );
      }
    } catch (e) {
      if (mounted) showMessage("Failed to load reports");
    }
    setState(() => isReportLoading = false);
    _dialogSetState?.call();
  }

  Future<void> fetchTodayPunchStatus() async {
    setState(() => isTodayStatusLoading = true);
    // Try cache first
    final cached = CacheService.getPunch();
    if (cached != null) {
      setState(() {
        punchInTime = cached['punch_in'];
        punchOutTime = cached['punch_out'];
        isPunchedIn =
            (punchInTime != null) &&
            (punchOutTime == null ||
                punchOutTime == "00:00" ||
                punchOutTime == "-");
        isTodayStatusLoading = false;
      });
    }
    try {
      final response = await http.post(
        Uri.parse("${baseUrl}get_today_punch/"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"empcode": widget.empcode}),
      );
      final data = jsonDecode(response.body);
      if (data["status"] == "success") {
        final pi = data["punch_in"];
        final po = data["punch_out"];
        await CacheService.savePunch(punchIn: pi, punchOut: po);
        setState(() {
          punchInTime = pi;
          punchOutTime = po;
          if (pi == null) {
            isPunchedIn = false;
          } else if (po == null || po == "00:00" || po == "-") {
            isPunchedIn = true;
          } else {
            isPunchedIn = false;
          }
        });
      }
    } catch (_) {}
    setState(() => isTodayStatusLoading = false);
  }

  Future<void> punchInApi() async {
    if (isPunching) return;
    setState(() => isPunching = true);
    _dialogSetState?.call();
    try {
      final response = await http.post(
        Uri.parse("${baseUrl}punch_in/"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "empcode": widget.empcode,
          "latitude": currentLat,
          "longitude": currentLon,
          "station": stationName,
        }),
      );
      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data["status"] == "success") {
        setState(() {
          punchInTime = data["in_time"];
          isPunchedIn = true;
          isPunching = false;
        });
        await CacheService.savePunch(
          punchIn: punchInTime,
          punchOut: punchOutTime,
        );
        _dialogSetState?.call();
        showMessage("Punch In successful!");
      } else {
        setState(() => isPunching = false);
        _dialogSetState?.call();
        showMessage(data["message"] ?? "Punch In failed");
      }
    } catch (e) {
      setState(() => isPunching = false);
      _dialogSetState?.call();
      showMessage("Punch In Failed");
    }
  }

  Future<void> punchOutApi() async {
    if (isPunching) return;
    setState(() => isPunching = true);
    _dialogSetState?.call();
    try {
      final response = await http.post(
        Uri.parse("${baseUrl}punch_out/"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "empcode": widget.empcode,
          "latitude": currentLat,
          "longitude": currentLon,
          "station": stationName,
        }),
      );
      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data["status"] == "success") {
        setState(() {
          punchOutTime = data["out_time"];
          isPunchedIn = false;
          isPunching = false;
        });
        await CacheService.savePunch(
          punchIn: punchInTime,
          punchOut: punchOutTime,
        );
        _dialogSetState?.call();
        showMessage("Punch Out successful!");
      } else {
        setState(() => isPunching = false);
        _dialogSetState?.call();
        showMessage(data["message"] ?? "Punch Out failed");
      }
    } catch (e) {
      setState(() => isPunching = false);
      _dialogSetState?.call();
      showMessage("Punch Out Failed");
    }
  }

  void showMessage(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _openApprovals() {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => ApprovalsScreen(
              empcode: widget.empcode,
              empname: widget.empname,
              odBaseUrl: odBaseUrl,
            ),
          ),
        )
        .then((_) => _fetchApprovalCount());
  }

  void openPage(Widget Function(StateSetter) contentBuilder, String title) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: title,
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, anim1, anim2) {
        return SafeArea(
          child: StatefulBuilder(
            builder: (context, dialogSetState) {
              _dialogSetState = () {
                if (mounted) dialogSetState(() {});
              };
              return Scaffold(
                backgroundColor: Colors.white,
                body: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.06),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF1565C0),
                            ),
                          ),
                          GestureDetector(
                            onTap: () {
                              _dialogSetState = null;
                              Navigator.of(context).pop();
                            },
                            child: Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.grey.shade100,
                                border: Border.all(color: Colors.grey.shade300),
                              ),
                              child: const Icon(
                                Icons.close,
                                size: 18,
                                color: Colors.black54,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(20),
                        child: contentBuilder(dialogSetState),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
      transitionBuilder: (context, anim1, anim2, child) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: anim1, curve: Curves.easeOut)),
          child: child,
        );
      },
    ).then((_) => _dialogSetState = null);
  }

  // ── App header ──────────────────────────────────────────────────────────────
  PreferredSizeWidget _appHeader() {
    return PreferredSize(
      preferredSize: const Size.fromHeight(60),
      child: Container(
        color: Colors.white,
        child: SafeArea(
          bottom: false,
          child: Container(
            height: 60,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.06),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                // Hamburger — opens drawer
                IconButton(
                  icon: Icon(Icons.menu, color: Colors.grey.shade700, size: 24),
                  onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                ),

                // Logo + name
                SvgPicture.asset('assets/images/medha_logo.svg', height: 24),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    "Medha Online Services",
                    style: TextStyle(
                      fontSize: 13,
                      fontFamily: 'Arial',
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFE72229),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),

                // Bell with badge
                GestureDetector(
                  onTap: _openApprovals,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Icon(
                          Icons.notifications_outlined,
                          color: Colors.grey.shade600,
                          size: 26,
                        ),
                        if (_totalPendingApprovals > 0)
                          Positioned(
                            right: -4,
                            top: -4,
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(
                                color: Colors.red,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                '$_totalPendingApprovals',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 8,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Slide-out Drawer ────────────────────────────────────────────────────────
  Widget _buildDrawer() {
    return Drawer(
      child: Column(
        children: [
          // Drawer header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 50, 20, 20),
            color: const Color(0xFF1565C0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: Colors.white.withOpacity(0.2),
                  child: Text(
                    widget.empname.substring(0, 1).toUpperCase(),
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  widget.empname,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  widget.empcode,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),

          // Menu items
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                _drawerSection('Attendance'),
                _drawerItem(
                  Icons.access_time,
                  'Time / Punch',
                  Colors.green,
                  () {
                    Navigator.pop(context);
                    fetchTodayPunchStatus().then(
                      (_) => openPage((_) => attendanceContent(), "Time"),
                    );
                  },
                ),
                _drawerItem(Icons.bar_chart, 'Time Card', Colors.blue, () {
                  Navigator.pop(context);
                  setState(() {
                    teamMembers = [];
                    reportData = [];
                    selectedEmpcode = null;
                    isReportLoading = true;
                  });
                  openPage((_) => reportsBlock(), "Time card");
                  fetchTeamMembers();
                }),

                _drawerSection('Leave & OD'),
                _drawerItem(
                  Icons.directions_walk,
                  'On Duty (OD)',
                  Colors.orange,
                  () {
                    Navigator.pop(context);
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => OdScreen(
                          empcode: widget.empcode,
                          empname: widget.empname,
                          baseUrl: odBaseUrl,
                        ),
                      ),
                    );
                  },
                ),
                _drawerItem(Icons.beach_access, 'Leave', Colors.teal, () {
                  Navigator.pop(context);
                  openPage((_) => _comingSoon('Leave'), 'Leave');
                }),
                _drawerItem(
                  Icons.event_note,
                  'Special Leave',
                  Colors.purple,
                  () {
                    Navigator.pop(context);
                    openPage(
                      (_) => _comingSoon('Special Leave'),
                      'Special Leave',
                    );
                  },
                ),
                _drawerItem(Icons.lock_clock, 'Permission', Colors.indigo, () {
                  Navigator.pop(context);
                  openPage((_) => _comingSoon('Permission'), 'Permission');
                }),

                _drawerSection('Approvals'),
                _drawerItem(
                  Icons.approval,
                  'My Approvals',
                  Colors.red,
                  () {
                    Navigator.pop(context);
                    _openApprovals();
                  },
                  badge: _totalPendingApprovals,
                ),

                _drawerSection('Info'),
                _drawerItem(Icons.train, 'Station Info', Colors.blueGrey, () {
                  Navigator.pop(context);
                  openPage((_) => stationDetailOverlay(), 'Station Details');
                }),
                _drawerItem(Icons.location_on, 'My Location', Colors.pink, () {
                  Navigator.pop(context);
                  openPage((_) => locationContent(), 'Location');
                }),
                _drawerItem(Icons.person, 'Profile', Colors.brown, () {
                  Navigator.pop(context);
                  openPage((_) => profileContent(), 'Profile');
                }),

                const Divider(),
                _drawerItem(Icons.logout, 'Logout', Colors.grey, () {
                  Navigator.pop(context);
                  _confirmLogout();
                }),
              ],
            ),
          ),

          // Version footer
          Container(
            padding: const EdgeInsets.all(12),
            child: Text(
              'v1.0.0  •  Medha Online Services',
              style: TextStyle(fontSize: 10, color: Colors.grey.shade400),
            ),
          ),
        ],
      ),
    );
  }

  Widget _drawerSection(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: Colors.grey.shade500,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  Widget _drawerItem(
    IconData icon,
    String label,
    Color color,
    VoidCallback onTap, {
    int badge = 0,
  }) {
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
      leading: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: 18, color: color),
      ),
      title: Text(
        label,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      trailing: badge > 0
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.red,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$badge',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            )
          : const Icon(Icons.chevron_right, size: 16, color: Colors.black26),
      onTap: onTap,
    );
  }

  void _confirmLogout() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Logout', style: TextStyle(fontSize: 16)),
        content: const Text(
          'Are you sure you want to logout?',
          style: TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              await CacheService.clear();
              if (mounted) {
                Navigator.of(
                  context,
                ).pushNamedAndRemoveUntil('/', (route) => false);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
  }

  // ── Quick actions grid (core only) ──────────────────────────────────────────
  Widget quickActions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Quick Actions',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Colors.grey.shade600,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            _actionButton(
              Icons.access_time,
              "Time",
              Colors.green.shade400,
              () async {
                await fetchTodayPunchStatus();
                openPage((_) => attendanceContent(), "Time");
              },
            ),
            _actionButton(
              Icons.bar_chart,
              "Time Card",
              Colors.blue.shade400,
              () {
                setState(() {
                  teamMembers = [];
                  reportData = [];
                  selectedEmpcode = null;
                  isReportLoading = true;
                });
                openPage((_) => reportsBlock(), "Time card");
                fetchTeamMembers();
              },
            ),
            _actionButton(
              Icons.directions_walk,
              "OD",
              Colors.orange.shade400,
              () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => OdScreen(
                      empcode: widget.empcode,
                      empname: widget.empname,
                      baseUrl: odBaseUrl,
                    ),
                  ),
                );
              },
            ),
            _actionButton(
              Icons.beach_access,
              "Leaves",
              Colors.teal.shade400,
              () {
                openPage((_) => _comingSoon('Leave'), 'Leave');
              },
            ),
            _actionButton(
              Icons.approval,
              "Approvals",
              Colors.red.shade400,
              _openApprovals,
              badge: _totalPendingApprovals,
            ),
          ],
        ),
      ],
    );
  }

  Widget _actionButton(
    IconData icon,
    String label,
    Color color,
    VoidCallback onTap, {
    int badge = 0,
  }) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: Colors.white, size: 30),
                ),
                if (badge > 0)
                  Positioned(
                    right: -4,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '$badge',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: 64,
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Station card ─────────────────────────────────────────────────────────────
  Widget stationCard() {
    return InkWell(
      onTap: () => openPage((_) => stationDetailOverlay(), "Station Details"),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.blue.shade100),
          boxShadow: [
            BoxShadow(
              color: Colors.blue.shade50,
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.train, color: Colors.blue.shade700, size: 18),
                const SizedBox(width: 8),
                const Text(
                  "Station Info",
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 10,
                    color: Color(0xFF1565C0),
                  ),
                ),
                const Spacer(),
                Icon(
                  Icons.chevron_right,
                  size: 16,
                  color: Colors.grey.shade400,
                ),
              ],
            ),
            const SizedBox(height: 12),
            (isLoading || isLocationLoading)
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    children: [
                      _infoRow("Station", stationName ?? "-"),
                      const Divider(),
                      _infoRow("Division", division ?? "-"),
                      const Divider(),
                      _infoRow(
                        "Distance (km)",
                        distance?.toStringAsFixed(2) ?? "-",
                      ),
                    ],
                  ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 10),
          ),
          Text(
            value,
            style: const TextStyle(fontSize: 10, color: Colors.black87),
          ),
        ],
      ),
    );
  }

  // ── Attendance content ───────────────────────────────────────────────────────
  Widget attendanceContent() {
    final bool bothDone =
        punchInTime != null &&
        punchOutTime != null &&
        punchOutTime != "00:00" &&
        punchOutTime != "-";

    return isTodayStatusLoading
        ? const Padding(
            padding: EdgeInsets.all(30),
            child: Center(child: CircularProgressIndicator()),
          )
        : Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.blue.shade100),
              boxShadow: [
                BoxShadow(
                  color: Colors.blue.shade50,
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 14,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0F6FF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.blue.shade100),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.calendar_today,
                        size: 14,
                        color: Colors.blue.shade600,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        DateFormat('dd MMM yyyy – EEEE').format(DateTime.now()),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: Colors.blue.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: bothDone
                            ? Colors.green.shade500
                            : isPunchedIn
                            ? Colors.blue.shade500
                            : Colors.orange.shade400,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      bothDone
                          ? "Attendance completed for today"
                          : isPunchedIn
                          ? "You are currently punched in"
                          : "Not punched in yet",
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: bothDone
                            ? Colors.green.shade600
                            : isPunchedIn
                            ? Colors.blue.shade600
                            : Colors.orange.shade700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                if (punchInTime != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 16,
                    ),
                    margin: const EdgeInsets.only(bottom: 20),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.blue.shade50),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        Column(
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.login,
                                  size: 14,
                                  color: Colors.green.shade600,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  "Punch In",
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Colors.green.shade600,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              punchInTime ?? "--:--",
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: Colors.green.shade700,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          width: 1,
                          height: 45,
                          color: Colors.blue.shade100,
                        ),
                        Column(
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.logout,
                                  size: 14,
                                  color: Colors.red.shade400,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  "Punch Out",
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Colors.red.shade400,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              (punchOutTime == null ||
                                      punchOutTime == "00:00" ||
                                      punchOutTime == "-")
                                  ? "--:--"
                                  : punchOutTime!,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color:
                                    (punchOutTime == null ||
                                        punchOutTime == "00:00" ||
                                        punchOutTime == "-")
                                    ? Colors.grey.shade400
                                    : Colors.red.shade600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                if (!bothDone)
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton.icon(
                      onPressed: isPunching
                          ? null
                          : (isPunchedIn ? punchOutApi : punchInApi),
                      icon: isPunching
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : Icon(
                              isPunchedIn ? Icons.logout : Icons.login,
                              size: 20,
                            ),
                      label: Text(
                        isPunching
                            ? "Please wait..."
                            : (isPunchedIn ? "Punch Out" : "Punch In"),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isPunchedIn
                            ? Colors.red.shade500
                            : Colors.green.shade600,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ),
                if (bothDone) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 16,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.green.shade200),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.check_circle,
                          color: Colors.green.shade600,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          "Attendance marked for today",
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.green.shade700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
  }

  Widget reportsBlock() {
    return ReportSection(
      isReportLoading: isReportLoading,
      reportData: reportData,
      teamMembers: teamMembers,
      selectedEmpcode: selectedEmpcode,
      onEmployeeSelected: (value) {
        setState(() => selectedEmpcode = value);
        fetchReportDataFor(value);
      },
    );
  }

  Widget locationContent() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.blue.shade100),
            boxShadow: [
              BoxShadow(
                color: Colors.blue.shade50,
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.location_on,
                    color: Colors.blue.shade700,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    "Location Info",
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 10,
                      color: Color(0xFF1565C0),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              isLocationLoading
                  ? const Center(child: CircularProgressIndicator())
                  : Column(
                      children: [
                        _infoRow("Latitude", currentLat.toString()),
                        const Divider(),
                        _infoRow("Longitude", currentLon.toString()),
                      ],
                    ),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget profileContent() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.blue.shade100),
        boxShadow: [
          BoxShadow(
            color: Colors.blue.shade50,
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.person, color: Colors.blue.shade700, size: 18),
              const SizedBox(width: 8),
              const Text(
                "Employee Info",
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 10,
                  color: Color(0xFF1565C0),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _infoRow("Employee Code", widget.empcode),
          const Divider(),
          _infoRow("Employee Name", widget.empname),
        ],
      ),
    );
  }

  Widget stationDetailOverlay() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.blue.shade100),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 20)],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.train, color: Colors.blue.shade700, size: 20),
              const SizedBox(width: 8),
              const Text(
                "Station Details",
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: Color(0xFF1565C0),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _infoRow("Station", stationName ?? "-"),
          const Divider(),
          _infoRow("Division", division ?? "-"),
          const Divider(),
          _infoRow("Distance (km)", distance?.toStringAsFixed(2) ?? "-"),
          const SizedBox(height: 18),
        ],
      ),
    );
  }

  Widget _comingSoon(String module) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.blue.shade100),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.construction, size: 48, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          Text(
            module,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            "Coming soon...",
            style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }

  // ── BUILD ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: _appHeader(),
      drawer: _buildDrawer(),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 10),
              quickActions(),
              const SizedBox(height: 20),
              stationCard(),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),

      // ── Bottom nav — 4 core items ─────────────────────────────────────────
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Color(0xFF1565C0),
          boxShadow: [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 8,
              offset: Offset(0, -2),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              // Home
              _navItem(Icons.home_outlined, "Home", true, () {}),
              // Location
              _navItem(
                Icons.location_on_outlined,
                "Location",
                false,
                () => openPage((_) => locationContent(), "Location"),
              ),

              // You
              _navItem(
                Icons.person_outlined,
                "You",
                false,
                () => openPage((_) => profileContent(), "Profile"),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem(
    IconData icon,
    String label,
    bool active,
    VoidCallback onTap,
  ) {
    return Expanded(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: active ? Colors.white : Colors.white70,
                size: 22,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  color: active ? Colors.white : Colors.white70,
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItemBadge(
    IconData icon,
    String label,
    int badge,
    VoidCallback onTap,
  ) {
    return Expanded(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(icon, color: Colors.white70, size: 22),
                  if (badge > 0)
                    Positioned(
                      right: -6,
                      top: -6,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '$badge',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 8,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                "Approvals",
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

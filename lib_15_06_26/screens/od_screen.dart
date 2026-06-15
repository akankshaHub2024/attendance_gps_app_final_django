import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../services/cache_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Entry point — called from Dashboard as a full page
// ─────────────────────────────────────────────────────────────────────────────
class OdScreen extends StatefulWidget {
  final String empcode;
  final String empname;
  final String baseUrl;

  const OdScreen({
    super.key,
    required this.empcode,
    required this.empname,
    required this.baseUrl,
  });

  @override
  State<OdScreen> createState() => _OdScreenState();
}

class _OdScreenState extends State<OdScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  List<Map<String, dynamic>> _teamMembers = [];
  String? _selectedEmpcode;
  bool _teamLoading = true;
  bool _isApprover = false;
  int _pendingCount = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadTeamMembers();
    _checkPending();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // ── Auth base URL (strip /od/ → /auth/) ────────────────────────────────
  String get _authBase => widget.baseUrl.replaceAll('/od/', '/auth/');

  Future<void> _loadTeamMembers() async {
    // Try cache first
    final cached = CacheService.getJsonList('team_members_${widget.empcode}');
    if (cached.isNotEmpty) {
      setState(() {
        _teamMembers = cached;
        _selectedEmpcode = widget.empcode;
        _teamLoading = false;
      });
    }

    try {
      final res = await http.post(
        Uri.parse('${_authBase}get_team_members/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'empcode': widget.empcode}),
      );
      final data = jsonDecode(res.body);
      if (data['status'] == 'success') {
        final raw = List<Map<String, dynamic>>.from(
          (data['data'] as List).map((e) => Map<String, dynamic>.from(e)),
        );
        raw.removeWhere((m) => m['value'].toString() == widget.empcode);
        raw.insert(0, {'value': widget.empcode, 'label': widget.empname});
        await CacheService.setJsonList('team_members_${widget.empcode}', raw);
        if (mounted) {
          setState(() {
            _teamMembers = raw;
            _selectedEmpcode = widget.empcode;
            _teamLoading = false;
          });
        }
      }
    } catch (_) {
      if (mounted) setState(() => _teamLoading = false);
    }
  }

  Future<void> _checkPending() async {
    final cached = CacheService.getOdPending();
    if (cached.isNotEmpty) {
      setState(() {
        _isApprover = true;
        _pendingCount = cached.length;
      });
    }
    try {
      final res = await http.post(
        Uri.parse('${widget.baseUrl}pending_approvals/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'empcode': widget.empcode}),
      );
      final data = jsonDecode(res.body);
      if (data['status'] == 'success') {
        final list = List<Map<String, dynamic>>.from(data['data']);
        await CacheService.saveOdPending(list);
        if (mounted) {
          setState(() {
            _isApprover = list.isNotEmpty;
            _pendingCount = list.length;
          });
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      // ── App bar with back arrow ──────────────────────────────────────────
      appBar: AppBar(
        backgroundColor: const Color(0xFF1565C0),
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 18),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'On Duty',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(46),
          child: Container(
            color: const Color(0xFF1565C0),
            child: TabBar(
              controller: _tabController,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white54,
              indicatorColor: Colors.white,
              indicatorWeight: 3,
              labelStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
              unselectedLabelStyle: const TextStyle(fontSize: 12),
              tabs: [
                const Tab(text: 'Apply OD'),
                const Tab(text: 'OD Reports'),
                Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Approvals'),
                      if (_isApprover && _pendingCount > 0) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.red,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$_pendingCount',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),

      body: TabBarView(
        controller: _tabController,
        children: [
          // Tab 1 — Apply
          _ApplyOdTab(
            empcode: widget.empcode,
            empname: widget.empname,
            baseUrl: widget.baseUrl,
            teamMembers: _teamMembers,
            teamLoading: _teamLoading,
            selectedEmpcode: _selectedEmpcode ?? widget.empcode,
            onEmployeeChanged: (v) => setState(() => _selectedEmpcode = v),
            onSubmitted: () => _tabController.animateTo(1),
          ),

          // Tab 2 — OD Reports
          _OdReportsTab(empcode: widget.empcode, baseUrl: widget.baseUrl),

          // Tab 3 — Approvals
          _ApprovalsTab(
            empcode: widget.empcode,
            baseUrl: widget.baseUrl,
            onActioned: _checkPending,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 1 — Apply OD  (unchanged from before, just pasted clean)
// ─────────────────────────────────────────────────────────────────────────────
class OdRow {
  DateTime? startDate;
  DateTime? endDate;
  String trType = '';
  String visitPlace = '';
  String purpose = '';
}

class _ApplyOdTab extends StatefulWidget {
  final String empcode;
  final String empname;
  final String baseUrl;
  final List<Map<String, dynamic>> teamMembers;
  final bool teamLoading;
  final String selectedEmpcode;
  final ValueChanged<String> onEmployeeChanged;
  final VoidCallback onSubmitted;

  const _ApplyOdTab({
    required this.empcode,
    required this.empname,
    required this.baseUrl,
    required this.teamMembers,
    required this.teamLoading,
    required this.selectedEmpcode,
    required this.onEmployeeChanged,
    required this.onSubmitted,
  });

  @override
  State<_ApplyOdTab> createState() => _ApplyOdTabState();
}

class _ApplyOdTabState extends State<_ApplyOdTab> {
  final List<OdRow> _rows = [OdRow()];
  bool _isSubmitting = false;

  String _fmt(DateTime? d) =>
      d == null ? '' : DateFormat('dd-MM-yyyy').format(d);
  String _isoFmt(DateTime? d) =>
      d == null ? '' : DateFormat('yyyy-MM-dd').format(d);

  String _dayTypeLabel(OdRow r) {
    if (r.startDate != null && r.endDate != null) return 'Full Day (FD)';
    if (r.startDate != null) return 'First Half (FH)';
    if (r.endDate != null) return 'Second Half (SH)';
    return '';
  }

  Future<DateTime?> _pickDate({DateTime? first}) async {
    final now = DateTime.now();
    return showDatePicker(
      context: context,
      initialDate: first ?? now,
      firstDate: first ?? DateTime(now.year, now.month, 1),
      lastDate: DateTime(now.year, now.month + 3, 0),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(primary: Color(0xFF1565C0)),
        ),
        child: child!,
      ),
    );
  }

  String? _validate() {
    final filled = _rows
        .where((r) => r.startDate != null || r.endDate != null)
        .toList();
    if (filled.isEmpty) return 'Fill at least one OD row';
    for (int i = 0; i < filled.length; i++) {
      final r = filled[i];
      if (r.trType.isEmpty) return 'Row ${i + 1}: Select trip type';
      if (r.visitPlace.trim().isEmpty) return 'Row ${i + 1}: Enter place';
      if (r.purpose.trim().isEmpty) return 'Row ${i + 1}: Enter purpose';
      if (r.startDate != null &&
          r.endDate != null &&
          r.endDate!.isBefore(r.startDate!))
        return 'Row ${i + 1}: End date before start date';
    }
    return null;
  }

  Future<void> _submit() async {
    final err = _validate();
    if (err != null) {
      _snack(err, true);
      return;
    }
    setState(() => _isSubmitting = true);

    final rows = _rows
        .where((r) => r.startDate != null || r.endDate != null)
        .map(
          (r) => {
            'start_date': _isoFmt(r.startDate),
            'end_date': _isoFmt(r.endDate),
            'tr_type': r.trType,
            'visit_place': r.visitPlace.trim(),
            'purpose': r.purpose.trim(),
          },
        )
        .toList();

    try {
      final res = await http.post(
        Uri.parse('${widget.baseUrl}apply_od/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'empcode': widget.selectedEmpcode,
          'created_by': widget.empcode,
          'applied_by_hr': widget.selectedEmpcode != widget.empcode,
          'rows': rows,
        }),
      );
      final data = jsonDecode(res.body);
      if (res.statusCode == 200 && data['status'] == 'success') {
        await CacheService.saveOdList([]);
        _showSuccess(
          data['ack'],
          List<Map<String, dynamic>>.from(data['data']),
        );
      } else {
        _snack(data['message'] ?? 'Failed', true);
      }
    } catch (e) {
      _snack('Network error: $e', true);
    }
    setState(() => _isSubmitting = false);
  }

  void _snack(String msg, bool err) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: err ? Colors.red.shade600 : Colors.green.shade600,
      ),
    );
  }

  void _showSuccess(int ack, List<Map<String, dynamic>> rows) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green.shade600),
            const SizedBox(width: 8),
            const Text('OD Applied!', style: TextStyle(fontSize: 15)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ACK No: $ack',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: Color(0xFF1565C0),
              ),
            ),
            const SizedBox(height: 10),
            ...rows.map(
              (r) => Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${r['start_date']}  →  ${r['end_date']}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${r['day_type']}  |  ${r['visit_place']}',
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Email sent to approver.',
              style: TextStyle(fontSize: 10, color: Colors.black45),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              setState(
                () => _rows
                  ..clear()
                  ..add(OdRow()),
              );
              widget.onSubmitted();
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Reporting person
          if (!widget.teamLoading && widget.teamMembers.length > 1) ...[
            _lbl('Applying For'),
            const SizedBox(height: 4),
            DropdownButtonFormField<String>(
              value: widget.selectedEmpcode,
              decoration: _deco(),
              style: const TextStyle(fontSize: 11, color: Colors.black87),
              items: widget.teamMembers
                  .map(
                    (m) => DropdownMenuItem(
                      value: m['value'].toString(),
                      child: Text(
                        '${m['value']} — ${m['label']}',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) widget.onEmployeeChanged(v);
              },
            ),
            const SizedBox(height: 14),
          ],

          // Note
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.orange.shade200),
            ),
            child: Text(
              'Start Date only = First Half  |  '
              'End Date only = Second Half  |  Both = Full Day',
              style: TextStyle(fontSize: 10, color: Colors.orange.shade800),
            ),
          ),

          // Rows
          ...List.generate(_rows.length, _buildRow),

          // Add row
          if (_rows.length < 3)
            GestureDetector(
              onTap: () => setState(() => _rows.add(OdRow())),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.add_circle_outline,
                      size: 16,
                      color: Colors.blue.shade600,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Add Row (${_rows.length}/3)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.blue.shade700,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Submit
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              onPressed: _isSubmitting ? null : _submit,
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.send, size: 18),
              label: Text(
                _isSubmitting ? 'Submitting...' : 'Apply OD',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1565C0),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildRow(int i) {
    final row = _rows[i];
    final label = _dayTypeLabel(row);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.blue.shade100),
        boxShadow: [
          BoxShadow(
            color: Colors.blue.shade50,
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'OD Row ${i + 1}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                  color: Color(0xFF1565C0),
                ),
              ),
              if (i > 0)
                GestureDetector(
                  onTap: () => setState(() => _rows.removeAt(i)),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.red.shade200),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.remove_circle_outline,
                          size: 13,
                          color: Colors.red.shade400,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Remove',
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.red.shade400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),

          // Dates
          Row(
            children: [
              Expanded(
                child: _dateFld(
                  'Start Date',
                  _fmt(row.startDate),
                  () async {
                    final d = await _pickDate();
                    if (d != null) setState(() => row.startDate = d);
                  },
                  () => setState(() => row.startDate = null),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _dateFld(
                  'End Date',
                  _fmt(row.endDate),
                  () async {
                    final d = await _pickDate(first: row.startDate);
                    if (d != null) setState(() => row.endDate = d);
                  },
                  () => setState(() => row.endDate = null),
                ),
              ),
            ],
          ),

          if (label.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: Colors.blue.shade700,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),

          _lbl('Trip Type'),
          const SizedBox(height: 4),
          DropdownButtonFormField<String>(
            value: row.trType.isEmpty ? null : row.trType,
            decoration: _deco(),
            style: const TextStyle(fontSize: 11, color: Colors.black87),
            hint: const Text('Select', style: TextStyle(fontSize: 11)),
            items: const [
              DropdownMenuItem(value: 'L', child: Text('Local')),
              DropdownMenuItem(value: 'NL', child: Text('Non-Local')),
            ],
            onChanged: (v) => setState(() => row.trType = v ?? ''),
          ),
          const SizedBox(height: 10),

          _lbl('Place to Visit'),
          const SizedBox(height: 4),
          TextFormField(
            initialValue: row.visitPlace,
            maxLength: 60,
            decoration: _deco(hint: 'Enter place'),
            style: const TextStyle(fontSize: 11),
            onChanged: (v) => row.visitPlace = v,
          ),
          const SizedBox(height: 6),

          _lbl('Purpose'),
          const SizedBox(height: 4),
          TextFormField(
            initialValue: row.purpose,
            maxLength: 100,
            maxLines: 2,
            decoration: _deco(hint: 'Enter purpose'),
            style: const TextStyle(fontSize: 11),
            onChanged: (v) => row.purpose = v,
          ),
        ],
      ),
    );
  }

  Widget _lbl(String t) => Text(
    t,
    style: const TextStyle(
      fontSize: 10,
      fontWeight: FontWeight.w600,
      color: Colors.black87,
    ),
  );

  InputDecoration _deco({String? hint}) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(fontSize: 11, color: Colors.black38),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    isDense: true,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: Colors.blue.shade100),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: Colors.blue.shade100),
    ),
    counterText: '',
  );

  Widget _dateFld(
    String label,
    String value,
    VoidCallback onTap,
    VoidCallback onClear,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _lbl(label),
        const SizedBox(height: 4),
        GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.blue.shade100),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.calendar_today,
                  size: 13,
                  color: Colors.blue.shade400,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    value.isEmpty ? 'dd-MM-yyyy' : value,
                    style: TextStyle(
                      fontSize: 11,
                      color: value.isEmpty ? Colors.black38 : Colors.black87,
                    ),
                  ),
                ),
                if (value.isNotEmpty)
                  GestureDetector(
                    onTap: onClear,
                    child: Icon(
                      Icons.close,
                      size: 13,
                      color: Colors.grey.shade400,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 2 — OD Reports  (matches your screenshot exactly)
// ─────────────────────────────────────────────────────────────────────────────
class _OdReportsTab extends StatefulWidget {
  final String empcode;
  final String baseUrl;
  const _OdReportsTab({required this.empcode, required this.baseUrl});

  @override
  State<_OdReportsTab> createState() => _OdReportsTabState();
}

class _OdReportsTabState extends State<_OdReportsTab> {
  final _assocCtrl = TextEditingController();
  List<Map<String, dynamic>> _list = [];
  bool _isLoading = false;
  bool _searched = false;

  DateTime _fromDate = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _toDate = DateTime.now();

  final _fmt = DateFormat('dd-MM-yyyy');

  @override
  void initState() {
    super.initState();
    _assocCtrl.text = widget.empcode;
    // Load cache
    final cached = CacheService.getOdList();
    if (cached.isNotEmpty) {
      setState(() {
        _list = cached;
        _searched = true;
      });
    }
  }

  @override
  void dispose() {
    _assocCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchReports() async {
    final search = _assocCtrl.text.trim();
    if (search.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Enter Assoc. Code')));
      return;
    }
    setState(() {
      _isLoading = true;
      _searched = true;
    });

    try {
      final res = await http.post(
        Uri.parse('${widget.baseUrl}my_od_list/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'empcode': widget.empcode,
          'search_empcode': search,
          'from_date': DateFormat('yyyy-MM-dd').format(_fromDate),
          'to_date': DateFormat('yyyy-MM-dd').format(_toDate),
        }),
      );
      final data = jsonDecode(res.body);
      if (data['status'] == 'success') {
        final list = List<Map<String, dynamic>>.from(data['data']);
        await CacheService.saveOdList(list);
        setState(() => _list = list);
      } else {
        setState(() => _list = []);
      }
    } catch (_) {
      setState(() => _list = CacheService.getOdList());
    }
    setState(() => _isLoading = false);
  }

  Future<void> _pickDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(DateTime.now().year - 2),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: _fromDate, end: _toDate),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(primary: Color(0xFF1565C0)),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        _fromDate = picked.start;
        _toDate = picked.end;
      });
    }
  }

  // Status styling
  Color _statusColor(String s) {
    switch (s) {
      case 'Approved':
        return Colors.green.shade700;
      case 'Rejected':
        return Colors.red.shade600;
      case 'Cancelled':
        return Colors.grey.shade600;
      default:
        return Colors.orange.shade700;
    }
  }

  Color _statusBg(String s) {
    switch (s) {
      case 'Approved':
        return Colors.green.shade50;
      case 'Rejected':
        return Colors.red.shade50;
      case 'Cancelled':
        return Colors.grey.shade100;
      default:
        return Colors.orange.shade50;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // ── Filter bar ─────────────────────────────────────────────────────
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            children: [
              // Row 1: Assoc code + date range + Show button
              Row(
                children: [
                  // Assoc code
                  SizedBox(
                    width: 110,
                    child: TextFormField(
                      controller: _assocCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Assoc. Code',
                        labelStyle: const TextStyle(fontSize: 10),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Date range picker
                  Expanded(
                    child: GestureDetector(
                      onTap: _pickDateRange,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.blue.shade200),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.date_range,
                              size: 13,
                              color: Colors.blue.shade600,
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                '${_fmt.format(_fromDate)}  →  ${_fmt.format(_toDate)}',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.blue.shade700,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Show button
                  SizedBox(
                    height: 36,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _fetchReports,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1565C0),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        elevation: 0,
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Text(
                              'Show',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // ── Summary chips ──────────────────────────────────────────────────
        if (_searched && _list.isNotEmpty)
          Container(
            color: const Color(0xFFF4F7FB),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _chip('Total', _list.length, Colors.blue.shade700),
                _chip(
                  'Approved',
                  _list.where((o) => o['status'] == 'Approved').length,
                  Colors.green.shade600,
                ),
                _chip(
                  'Pending',
                  _list.where((o) => o['status'] == 'Approval Pending').length,
                  Colors.orange.shade600,
                ),
                _chip(
                  'Rejected',
                  _list.where((o) => o['status'] == 'Rejected').length,
                  Colors.red.shade500,
                ),
                _chip(
                  'Cancelled',
                  _list.where((o) => o['status'] == 'Cancelled').length,
                  Colors.grey.shade500,
                ),
              ],
            ),
          ),

        // ── Table header ───────────────────────────────────────────────────
        if (_searched && _list.isNotEmpty)
          Container(
            color: const Color(0xFF1565C0),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: const [
                _ColHead('Ack.No', 60),
                _ColHead('Code', 60),
                _ColHead('Name', 110),
                _ColHead('Start', 80),
                _ColHead('End', 80),
                _ColHead('Day', 40),
                _ColHead('Place', 90),
                _ColHead('Status', 80),
              ],
            ),
          ),

        // ── Records ────────────────────────────────────────────────────────
        Expanded(
          child: !_searched
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.search, size: 48, color: Colors.grey.shade300),
                      const SizedBox(height: 8),
                      Text(
                        'Enter Assoc. Code and tap Show',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade400,
                        ),
                      ),
                    ],
                  ),
                )
              : _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _list.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.inbox_outlined,
                        size: 48,
                        color: Colors.grey.shade300,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'No OD records found',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade400,
                        ),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  itemCount: _list.length,
                  separatorBuilder: (_, __) =>
                      Divider(height: 1, color: Colors.grey.shade100),
                  itemBuilder: (_, i) {
                    final od = _list[i];
                    final status = od['status'] as String;
                    final isEven = i % 2 == 0;

                    return InkWell(
                      onTap: () => _showDetail(od),
                      child: Container(
                        color: isEven ? Colors.white : const Color(0xFFF8FAFF),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            _cell(
                              '${od['ack']}',
                              60,
                              bold: true,
                              color: const Color(0xFF1565C0),
                            ),
                            _cell('${od['empcode']}', 60),
                            _cell('${od['empname']}', 110),
                            _cell('${od['start_date']}', 80),
                            _cell('${od['end_date']}', 80),
                            _cell('${od['day_type']}', 40),
                            _cell('${od['visit_place']}', 90),
                            // Status badge
                            SizedBox(
                              width: 80,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: _statusBg(status),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  status,
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    color: _statusColor(status),
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),

        // Record count footer
        if (_searched && _list.isNotEmpty)
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Text(
                  '${_list.length} record${_list.length != 1 ? 's' : ''} found',
                  style: TextStyle(fontSize: 10, color: Colors.grey.shade500),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // Detail bottom sheet on row tap
  void _showDetail(Map<String, dynamic> od) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'ACK: ${od['ack']}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: Color(0xFF1565C0),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _statusBg(od['status']),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    od['status'],
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _statusColor(od['status']),
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            _detailRow('Employee', '${od['empcode']} — ${od['empname']}'),
            _detailRow('Designation', od['designation'] ?? ''),
            _detailRow('Start Date', od['start_date']),
            _detailRow('End Date', od['end_date']),
            _detailRow('Day Type', od['day_type']),
            _detailRow(
              'Trip Type',
              od['tr_type'] == 'L' ? 'Local' : 'Non-Local',
            ),
            _detailRow('Place', od['visit_place']),
            _detailRow('Purpose', od['purpose']),
            _detailRow('Applied', od['apply_date']),
            if ((od['reject_reason'] ?? '').isNotEmpty)
              _detailRow(
                'Remarks',
                od['reject_reason'],
                valueColor: Colors.red.shade600,
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Colors.black54,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 11,
                color: valueColor ?? Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, int count, Color color) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$count',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(label, style: TextStyle(fontSize: 9, color: Colors.grey.shade500)),
      ],
    );
  }

  Widget _cell(String text, double width, {bool bold = false, Color? color}) {
    return SizedBox(
      width: width,
      child: Text(
        text,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 10,
          fontWeight: bold ? FontWeight.w700 : FontWeight.normal,
          color: color ?? Colors.black87,
        ),
      ),
    );
  }
}

// Table header column
class _ColHead extends StatelessWidget {
  final String text;
  final double width;
  const _ColHead(this.text, this.width);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 3 — Approvals (unchanged, just pasted clean)
// ─────────────────────────────────────────────────────────────────────────────
class _ApprovalsTab extends StatefulWidget {
  final String empcode;
  final String baseUrl;
  final VoidCallback onActioned;
  const _ApprovalsTab({
    required this.empcode,
    required this.baseUrl,
    required this.onActioned,
  });

  @override
  State<_ApprovalsTab> createState() => _ApprovalsTabState();
}

class _ApprovalsTabState extends State<_ApprovalsTab> {
  List<Map<String, dynamic>> _pending = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    final cached = CacheService.getOdPending();
    if (cached.isNotEmpty)
      setState(() {
        _pending = cached;
        _isLoading = false;
      });
    _fetchPending();
  }

  Future<void> _fetchPending() async {
    setState(() => _isLoading = true);
    try {
      final res = await http.post(
        Uri.parse('${widget.baseUrl}pending_approvals/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'empcode': widget.empcode}),
      );
      final data = jsonDecode(res.body);
      if (data['status'] == 'success') {
        final list = List<Map<String, dynamic>>.from(data['data']);
        await CacheService.saveOdPending(list);
        setState(() => _pending = list);
      }
    } catch (_) {
      setState(() => _pending = CacheService.getOdPending());
    }
    setState(() => _isLoading = false);
  }

  Future<void> _takeAction(Map<String, dynamic> od, String action) async {
    final ctrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(
              action == 'approve' ? Icons.check_circle : Icons.cancel,
              color: action == 'approve'
                  ? Colors.green.shade600
                  : Colors.red.shade500,
            ),
            const SizedBox(width: 8),
            Text(
              action == 'approve' ? 'Approve OD' : 'Reject OD',
              style: const TextStyle(fontSize: 15),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'ACK: ${od['ack']}  |  ${od['empname']}',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
            ),
            Text(
              '${od['start_date']} → ${od['end_date']}',
              style: const TextStyle(fontSize: 10, color: Colors.black54),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: action == 'approve'
                    ? 'Comments (optional)'
                    : 'Reason for rejection (required)',
                hintStyle: const TextStyle(fontSize: 11, color: Colors.black38),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                contentPadding: const EdgeInsets.all(10),
                isDense: true,
              ),
              style: const TextStyle(fontSize: 11),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: action == 'approve'
                  ? Colors.green.shade600
                  : Colors.red.shade500,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(action == 'approve' ? 'Approve' : 'Reject'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    if (action == 'reject' && ctrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter reason for rejection'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      final res = await http.post(
        Uri.parse('${widget.baseUrl}action_od/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'ack': od['ack'],
          'action': action,
          'approver_empcode': widget.empcode,
          'comments': ctrl.text.trim(),
        }),
      );
      final data = jsonDecode(res.body);
      if (data['status'] == 'success') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['message']),
            backgroundColor: action == 'approve'
                ? Colors.green.shade600
                : Colors.red.shade500,
          ),
        );
        await _fetchPending();
        widget.onActioned();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['message'] ?? 'Action failed'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Network error: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          color: Colors.white,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${_pending.length} Pending Approval${_pending.length != 1 ? 's' : ''}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1565C0),
                ),
              ),
              GestureDetector(
                onTap: _fetchPending,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1565C0),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.refresh,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),

        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _pending.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        size: 48,
                        color: Colors.green.shade300,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'No pending approvals',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade500,
                        ),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _pending.length,
                  itemBuilder: (_, i) {
                    final od = _pending[i];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.orange.shade100),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.orange.shade50,
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 16,
                                  backgroundColor: Colors.blue.shade50,
                                  child: Text(
                                    (od['empname'] as String? ?? '?')
                                        .substring(0, 1)
                                        .toUpperCase(),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: Colors.blue.shade700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        od['empname'] ?? '',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12,
                                        ),
                                      ),
                                      Text(
                                        '${od['empcode']}  •  ${od['designation'] ?? ''}',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: Colors.grey.shade500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.orange.shade50,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'ACK ${od['ack']}',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.orange.shade700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 14),
                            Row(
                              children: [
                                Icon(
                                  Icons.calendar_today,
                                  size: 11,
                                  color: Colors.grey.shade500,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${od['start_date']}  →  ${od['end_date']}  (${od['day_type']})',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(
                                  Icons.location_on,
                                  size: 11,
                                  color: Colors.grey.shade500,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    '${od['visit_place']}  •  '
                                    '${od['tr_type'] == 'L' ? 'Local' : 'Non-Local'}',
                                    style: const TextStyle(fontSize: 10),
                                  ),
                                ),
                              ],
                            ),
                            if ((od['purpose'] ?? '').isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                od['purpose'],
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Colors.black54,
                                ),
                              ),
                            ],
                            Text(
                              'Applied: ${od['apply_date']}',
                              style: TextStyle(
                                fontSize: 9,
                                color: Colors.grey.shade400,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => _takeAction(od, 'reject'),
                                    icon: const Icon(Icons.close, size: 14),
                                    label: const Text(
                                      'Reject',
                                      style: TextStyle(fontSize: 11),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.red.shade500,
                                      side: BorderSide(
                                        color: Colors.red.shade300,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: () => _takeAction(od, 'approve'),
                                    icon: const Icon(Icons.check, size: 14),
                                    label: const Text(
                                      'Approve',
                                      style: TextStyle(fontSize: 11),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.green.shade600,
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      elevation: 0,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

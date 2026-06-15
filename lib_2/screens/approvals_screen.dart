import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../services/cache_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Unified Approvals Screen — all modules in one place
// ─────────────────────────────────────────────────────────────────────────────
class ApprovalsScreen extends StatefulWidget {
  final String empcode;
  final String empname;
  final String odBaseUrl;

  const ApprovalsScreen({
    super.key,
    required this.empcode,
    required this.empname,
    required this.odBaseUrl,
  });

  @override
  State<ApprovalsScreen> createState() => _ApprovalsScreenState();
}

class _ApprovalsScreenState extends State<ApprovalsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Counts per module — for tab badges
  int _odCount = 0;
  int _leaveCount = 0;
  int _specLeaveCount = 0;
  int _permCount = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _fetchCounts();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _fetchCounts() async {
    try {
      final res = await http.post(
        Uri.parse('${widget.odBaseUrl}pending_approvals_count/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'empcode': widget.empcode}),
      );
      final data = jsonDecode(res.body);
      if (data['status'] == 'success') {
        final counts = data['counts'];
        if (mounted) {
          setState(() {
            _odCount = counts['od'] ?? 0;
            _leaveCount = counts['leave'] ?? 0;
            _specLeaveCount = counts['spec_leave'] ?? 0;
            _permCount = counts['permission'] ?? 0;
          });
        }
      }
    } catch (_) {}
  }

  // ── Tab label with badge ───────────────────────────────────────────────────
  Widget _tabLabel(String label, int count) {
    return Tab(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label),
          if (count > 0) ...[
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.red,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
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
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1565C0),
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 18),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Approvals',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, size: 20),
            onPressed: _fetchCounts,
            tooltip: 'Refresh counts',
          ),
        ],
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
              isScrollable: true,
              labelStyle: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
              unselectedLabelStyle: const TextStyle(fontSize: 11),
              tabs: [
                _tabLabel('OD', _odCount),
                _tabLabel('Leave', _leaveCount),
                _tabLabel('Spec. Leave', _specLeaveCount),
                _tabLabel('Permission', _permCount),
              ],
            ),
          ),
        ),
      ),

      body: TabBarView(
        controller: _tabController,
        children: [
          // OD Approvals
          _OdApprovalsTab(
            empcode: widget.empcode,
            baseUrl: widget.odBaseUrl,
            onActioned: _fetchCounts,
          ),

          // Leave — coming soon placeholder
          _ComingSoonTab(
            module: 'Leave',
            icon: Icons.beach_access,
            color: Colors.teal,
          ),

          // Special Leave — coming soon placeholder
          _ComingSoonTab(
            module: 'Special Leave',
            icon: Icons.event_note,
            color: Colors.purple,
          ),

          // Permission — coming soon placeholder
          _ComingSoonTab(
            module: 'Permission',
            icon: Icons.lock_clock,
            color: Colors.indigo,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Coming Soon placeholder for future modules
// ─────────────────────────────────────────────────────────────────────────────
class _ComingSoonTab extends StatelessWidget {
  final String module;
  final IconData icon;
  final Color color;

  const _ComingSoonTab({
    required this.module,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 36, color: color),
          ),
          const SizedBox(height: 16),
          Text(
            '$module Approvals',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Coming soon...',
            style: TextStyle(fontSize: 13, color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// OD Approvals Tab — matches CI approval screen exactly
// Approve / Reject / Cancel with comments
// ─────────────────────────────────────────────────────────────────────────────
class _OdApprovalsTab extends StatefulWidget {
  final String empcode;
  final String baseUrl;
  final VoidCallback onActioned;

  const _OdApprovalsTab({
    required this.empcode,
    required this.baseUrl,
    required this.onActioned,
  });

  @override
  State<_OdApprovalsTab> createState() => _OdApprovalsTabState();
}

class _OdApprovalsTabState extends State<_OdApprovalsTab> {
  List<Map<String, dynamic>> _pending = [];
  bool _isLoading = true;
  bool _isActioning = false;

  // Track selected action per ACK:  ack → 'approve'/'reject'/'cancel'/null
  final Map<int, String?> _selectedActions = {};
  final Map<int, TextEditingController> _commentControllers = {};

  @override
  void initState() {
    super.initState();
    final cached = CacheService.getOdPending();
    if (cached.isNotEmpty) {
      setState(() {
        _pending = cached;
        _isLoading = false;
      });
      _initControllers();
    }
    _fetchPending();
  }

  @override
  void dispose() {
    for (final c in _commentControllers.values) c.dispose();
    super.dispose();
  }

  void _initControllers() {
    for (final od in _pending) {
      final ack = od['ack'] as int;
      _commentControllers[ack] ??= TextEditingController();
      _selectedActions[ack] ??= null;
    }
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
        _initControllers();
      }
    } catch (_) {
      setState(() => _pending = CacheService.getOdPending());
      _initControllers();
    }
    setState(() => _isLoading = false);
  }

  // Submit ALL actioned rows at once — mirrors CI "Submit" button
  Future<void> _submitAll() async {
    final toSubmit = _selectedActions.entries
        .where((e) => e.value != null)
        .toList();

    if (toSubmit.isEmpty) {
      _snack('Please select action for at least one record', true);
      return;
    }

    // Validate reject/cancel need a reason
    for (final entry in toSubmit) {
      final action = entry.value!;
      final comment = _commentControllers[entry.key]?.text.trim() ?? '';
      if ((action == 'reject' || action == 'cancel') && comment.isEmpty) {
        _snack(
          'ACK ${entry.key}: Enter reason for ${action == 'reject' ? 'Rejection' : 'Cancellation'}',
          true,
        );
        return;
      }
    }

    // Confirm dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.send, color: Color(0xFF1565C0)),
            SizedBox(width: 8),
            Text('Submit Actions', style: TextStyle(fontSize: 15)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'You are about to submit ${toSubmit.length} action(s):',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 10),
            ...toSubmit.map((e) {
              final actionLabel = e.value == 'approve'
                  ? 'Approve'
                  : e.value == 'reject'
                  ? 'Reject'
                  : 'Cancel';
              final color = e.value == 'approve'
                  ? Colors.green.shade600
                  : e.value == 'reject'
                  ? Colors.red.shade500
                  : Colors.grey.shade600;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Text(
                      'ACK ${e.key}:  ',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: color.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        actionLabel,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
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
              backgroundColor: const Color(0xFF1565C0),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('Submit'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isActioning = true);

    int successCount = 0;
    int failCount = 0;

    for (final entry in toSubmit) {
      try {
        final res = await http.post(
          Uri.parse('${widget.baseUrl}action_od/'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'ack': entry.key,
            'action': entry.value,
            'approver_empcode': widget.empcode,
            'comments': _commentControllers[entry.key]?.text.trim() ?? '',
          }),
        );
        final data = jsonDecode(res.body);
        if (data['status'] == 'success') {
          successCount++;
        } else {
          failCount++;
        }
      } catch (_) {
        failCount++;
      }
    }

    setState(() => _isActioning = false);

    if (successCount > 0) {
      _snack('$successCount action(s) submitted successfully', false);
      await _fetchPending();
      widget.onActioned();
    }
    if (failCount > 0) {
      _snack('$failCount action(s) failed', true);
    }
  }

  void _snack(String msg, bool isErr) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isErr ? Colors.red.shade600 : Colors.green.shade600,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_pending.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check_circle_outline,
              size: 64,
              color: Colors.green.shade300,
            ),
            const SizedBox(height: 12),
            const Text(
              'No pending OD approvals',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.black54,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'All caught up!',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade400),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        // ── Header summary bar ───────────────────────────────────────────────
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_pending.length} OD Request${_pending.length != 1 ? 's' : ''} Pending',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF1565C0),
                    ),
                  ),
                  Text(
                    '${_selectedActions.values.where((v) => v != null).length} selected for action',
                    style: TextStyle(fontSize: 10, color: Colors.grey.shade500),
                  ),
                ],
              ),
              Row(
                children: [
                  // Refresh
                  GestureDetector(
                    onTap: _fetchPending,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.refresh,
                        size: 16,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Submit all
                  ElevatedButton.icon(
                    onPressed: _isActioning ? null : _submitAll,
                    icon: _isActioning
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(Icons.send, size: 14),
                    label: Text(
                      _isActioning ? 'Submitting...' : 'Submit',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1565C0),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      elevation: 0,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // ── Table header — mirrors CI ─────────────────────────────────────────
        Container(
          color: const Color(0xFF1565C0),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: const [
                _TH('Ack.No', 56),
                _TH('Code', 60),
                _TH('Name', 110),
                _TH('Desig.', 100),
                _TH('Start', 80),
                _TH('End', 80),
                _TH('Day', 36),
                _TH('Type', 36),
                _TH('Place', 90),
                _TH('Purpose', 90),
                _TH('Action', 160),
              ],
            ),
          ),
        ),

        // ── Records list ──────────────────────────────────────────────────────
        Expanded(
          child: ListView.separated(
            itemCount: _pending.length,
            separatorBuilder: (_, __) =>
                Divider(height: 1, color: Colors.grey.shade200),
            itemBuilder: (_, i) {
              final od = _pending[i];
              final ack = od['ack'] as int;
              final isEven = i % 2 == 0;
              final ctrl = _commentControllers[ack] ??= TextEditingController();
              final sel = _selectedActions[ack];

              return Container(
                color: isEven ? Colors.white : const Color(0xFFF8FAFF),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ACK
                      _cell(
                        '$ack',
                        56,
                        bold: true,
                        color: const Color(0xFF1565C0),
                      ),
                      _cell('${od['empcode']}', 60),
                      _cell('${od['empname']}', 110),
                      _cell('${od['designation'] ?? ''}', 100),
                      _cell('${od['start_date']}', 80),
                      _cell('${od['end_date']}', 80),
                      _cell('${od['day_type']}', 36),
                      _cell('OD', 36),
                      _cell('${od['visit_place']}', 90),
                      _cell('${od['purpose']}', 90),

                      // ── Action column — radio buttons like CI ────────────
                      SizedBox(
                        width: 160,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Approve
                            _radioOption(
                              label: 'Approve',
                              value: 'approve',
                              groupValue: sel,
                              color: Colors.green.shade600,
                              onChanged: (v) =>
                                  setState(() => _selectedActions[ack] = v),
                            ),
                            // Reject
                            _radioOption(
                              label: 'Reject',
                              value: 'reject',
                              groupValue: sel,
                              color: Colors.red.shade500,
                              onChanged: (v) =>
                                  setState(() => _selectedActions[ack] = v),
                            ),
                            // Cancel
                            _radioOption(
                              label: 'Cancel',
                              value: 'cancel',
                              groupValue: sel,
                              color: Colors.grey.shade600,
                              onChanged: (v) =>
                                  setState(() => _selectedActions[ack] = v),
                            ),

                            // Comment box — shows when Reject or Cancel selected
                            if (sel == 'reject' || sel == 'cancel') ...[
                              const SizedBox(height: 6),
                              SizedBox(
                                width: 150,
                                child: TextField(
                                  controller: ctrl,
                                  maxLines: 2,
                                  decoration: InputDecoration(
                                    hintText: sel == 'reject'
                                        ? 'Rejection reason *'
                                        : 'Cancellation reason *',
                                    hintStyle: const TextStyle(
                                      fontSize: 9,
                                      color: Colors.black38,
                                    ),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 6,
                                    ),
                                    isDense: true,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(6),
                                      borderSide: BorderSide(
                                        color: Colors.red.shade200,
                                      ),
                                    ),
                                  ),
                                  style: const TextStyle(fontSize: 10),
                                ),
                              ),
                            ],
                            // Optional comment for Approve
                            if (sel == 'approve') ...[
                              const SizedBox(height: 6),
                              SizedBox(
                                width: 150,
                                child: TextField(
                                  controller: ctrl,
                                  maxLines: 1,
                                  decoration: InputDecoration(
                                    hintText: 'Comments (optional)',
                                    hintStyle: const TextStyle(
                                      fontSize: 9,
                                      color: Colors.black38,
                                    ),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 6,
                                    ),
                                    isDense: true,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  style: const TextStyle(fontSize: 10),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),

        // ── Bottom Submit bar ────────────────────────────────────────────────
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: _isActioning ? null : _submitAll,
              icon: _isActioning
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
                _isActioning
                    ? 'Submitting...'
                    : 'Submit ${_selectedActions.values.where((v) => v != null).length > 0 ? '(${_selectedActions.values.where((v) => v != null).length})' : 'Actions'}',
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
        ),
      ],
    );
  }

  Widget _radioOption({
    required String label,
    required String value,
    required String? groupValue,
    required Color color,
    required ValueChanged<String?> onChanged,
  }) {
    return GestureDetector(
      onTap: () => onChanged(groupValue == value ? null : value),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: Radio<String>(
              value: value,
              groupValue: groupValue,
              onChanged: onChanged,
              activeColor: color,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: color,
              fontWeight: groupValue == value
                  ? FontWeight.w700
                  : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _cell(String text, double width, {bool bold = false, Color? color}) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Text(
          text,
          overflow: TextOverflow.ellipsis,
          maxLines: 2,
          style: TextStyle(
            fontSize: 10,
            fontWeight: bold ? FontWeight.w700 : FontWeight.normal,
            color: color ?? Colors.black87,
          ),
        ),
      ),
    );
  }
}

// Table header widget
class _TH extends StatelessWidget {
  final String text;
  final double width;
  const _TH(this.text, this.width);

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

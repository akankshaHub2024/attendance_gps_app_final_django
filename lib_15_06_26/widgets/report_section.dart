import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class ReportSection extends StatelessWidget {
  final bool isReportLoading;
  final List<Map<String, dynamic>> reportData;
  final List<Map<String, dynamic>> teamMembers;
  final String? selectedEmpcode;
  final void Function(String) onEmployeeSelected;

  const ReportSection({
    super.key,
    required this.isReportLoading,
    required this.reportData,
    required this.teamMembers,
    required this.selectedEmpcode,
    required this.onEmployeeSelected,
  });

  // ✅ Only the first 4 columns get fixed widths.
  // The last column (Punch Out) uses Expanded so it always fills the rest.
  static const double _slFlex = 0.09;
  static const double _dateFlex = 0.26;
  static const double _dayFlex = 0.15;
  static const double _inFlex = 0.25;
  // Punch Out = remaining space (no fixed width = no clipping)

  static const String _font = 'ArialCustom';

  @override
  Widget build(BuildContext context) {
    final selectedMember = teamMembers.firstWhere(
      (m) => m["value"]?.toString() == selectedEmpcode,
      orElse: () => <String, dynamic>{},
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Employee selector ──
        if (teamMembers.isNotEmpty) ...[
          GestureDetector(
            onTap: () => _openEmployeeSearch(context),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.blue.shade100),
                boxShadow: [
                  BoxShadow(
                    color: Colors.blue.shade50,
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      selectedMember.isNotEmpty
                          ? "${selectedMember["value"]} - ${selectedMember["label"]}"
                          : "Select Employee",
                      style: TextStyle(
                        fontSize: 12,
                        fontFamily: _font,
                        color: selectedMember.isNotEmpty
                            ? Colors.black87
                            : Colors.grey.shade600,
                      ),
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // ── States ──
        if (isReportLoading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(40),
              child: CircularProgressIndicator(),
            ),
          )
        else if (reportData.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: Column(
                children: [
                  Icon(
                    Icons.inbox_outlined,
                    size: 48,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    "No records found",
                    style: TextStyle(
                      fontSize: 13,
                      fontFamily: _font,
                      color: Colors.grey.shade500,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          // ✅ LayoutBuilder gives us real available width
          LayoutBuilder(
            builder: (context, constraints) {
              final total = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : MediaQuery.of(context).size.width;

              // 4 dividers × 1px = 4px reserved
              final usable = total - 4;

              final slW = usable * _slFlex;
              final dateW = usable * _dateFlex;
              final dayW = usable * _dayFlex;
              final inW = usable * _inFlex;
              // outW = whatever is left — guaranteed to show fully

              return _buildTable(slW, dateW, dayW, inW);
            },
          ),
      ],
    );
  }

  // ════════════════════════════════════════════════════════
  // TABLE
  // ════════════════════════════════════════════════════════
  Widget _buildTable(double slW, double dateW, double dayW, double inW) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.blue.shade50,
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Frozen header
          _buildHeader(slW, dateW, dayW, inW),

          // Scrollable rows
          SizedBox(
            height: 430,
            child: SingleChildScrollView(
              child: Column(
                children: List.generate(
                  reportData.length,
                  (i) => _buildRow(i, reportData[i], slW, dateW, dayW, inW),
                ),
              ),
            ),
          ),

          _buildFooter(),
        ],
      ),
    );
  }

  // ── Header ──────────────────────────────────────────────
  Widget _buildHeader(double slW, double dateW, double dayW, double inW) {
    return Container(
      color: const Color(0xFF1565C0),
      child: IntrinsicHeight(
        child: Row(
          children: [
            _hCell("Sl\nNo", width: slW),
            _vDiv(Colors.blue.shade300),
            _hCell("Date", width: dateW),
            _vDiv(Colors.blue.shade300),
            _hCell("Day", width: dayW),
            _vDiv(Colors.blue.shade300),
            _hCell("Punch\nIn", width: inW),
            _vDiv(Colors.blue.shade300),
            // ✅ Punch Out header uses Expanded — fills remaining width
            _hCell("Punch\nOut", expanded: true),
          ],
        ),
      ),
    );
  }

  Widget _hCell(String text, {double? width, bool expanded = false}) {
    final cell = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 12,
            fontFamily: _font,
            fontWeight: FontWeight.w800,
            color: Colors.white,
            height: 1.3,
          ),
        ),
      ),
    );

    if (expanded) return Expanded(child: cell);
    return SizedBox(width: width, child: cell);
  }

  // ── Row ─────────────────────────────────────────────────
  Widget _buildRow(
    int index,
    Map<String, dynamic> record,
    double slW,
    double dateW,
    double dayW,
    double inW,
  ) {
    // Parse date & day
    final rawDate = record["date"]?.toString() ?? "-";
    String date = "-";
    String dayName = "-";
    try {
      late DateTime dt;
      if (rawDate.contains("GMT") || rawDate.contains(",")) {
        dt = DateFormat(
          "EEE, dd MMM yyyy HH:mm:ss 'GMT'",
          "en_US",
        ).parseUtc(rawDate).toLocal();
      } else {
        dt = DateTime.parse(rawDate).toLocal();
      }
      date = DateFormat("dd-MM-yyyy").format(dt);
      dayName = DateFormat("EEE").format(dt);
    } catch (_) {
      try {
        final p = rawDate.split("-");
        if (p.length == 3) {
          final dt2 = p[0].length == 4
              ? DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]))
              : DateTime(int.parse(p[2]), int.parse(p[1]), int.parse(p[0]));
          date = DateFormat("dd-MM-yy").format(dt2);
          dayName = DateFormat("EEE").format(dt2);
        }
      } catch (_) {
        date = rawDate;
      }
    }

    // Parse times
    final punchIn = _fmtTime(record["punch_in"]?.toString() ?? "");
    final rawOut = record["punch_out"]?.toString() ?? "";
    final punchOut =
        (rawOut.isEmpty ||
            rawOut == "00:00" ||
            rawOut == "-" ||
            rawOut == "null")
        ? "--:--"
        : _fmtTime(rawOut);

    final isComplete = punchOut != "--:--";
    final Color rowBg = Colors.white;

    return Column(
      children: [
        Container(
          color: rowBg,
          child: IntrinsicHeight(
            child: Row(
              children: [
                _dCell(
                  "${index + 1}",
                  width: slW,
                  color: Colors.black87,
                  fw: FontWeight.w600,
                ),
                _vDiv(Colors.blue.shade50),
                _dCell(
                  date,
                  width: dateW,
                  color: Colors.black87,
                  fw: FontWeight.w600,
                ),
                _vDiv(Colors.blue.shade50),
                _dCell(dayName, width: dayW, fw: FontWeight.w700),
                _vDiv(Colors.blue.shade50),
                _dCell(
                  punchIn,
                  width: inW,
                  color: punchIn == "--:--"
                      ? Colors.grey.shade400
                      : Colors.green.shade700,
                  fw: FontWeight.w700,
                ),
                _vDiv(Colors.blue.shade50),
                // ✅ Punch Out uses Expanded — never clipped on any screen
                _dCell(
                  punchOut,
                  expanded: true,
                  color: isComplete
                      ? Colors.red.shade700
                      : Colors.grey.shade400,
                  fw: FontWeight.w700,
                ),
              ],
            ),
          ),
        ),
        Divider(height: 1, thickness: 1, color: Colors.blue.shade50),
      ],
    );
  }

  Widget _dCell(
    String text, {
    double? width,
    bool expanded = false,
    Color? color,
    FontWeight fw = FontWeight.w500,
  }) {
    final cell = Padding(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.center,
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            fontFamily: _font,
            color: color ?? Colors.black87,
            fontWeight: fw,
          ),
        ),
      ),
    );

    if (expanded) return Expanded(child: cell);
    return SizedBox(width: width, child: cell);
  }

  Widget _vDiv(Color color) => Container(width: 1, color: color);

  // ── Footer ──────────────────────────────────────────────
  Widget _buildFooter() {
    final completeCount = reportData.where((r) {
      final out = r["punch_out"]?.toString() ?? "";
      return out.isNotEmpty && out != "00:00" && out != "-" && out != "null";
    }).length;

    return Container(
      color: const Color(0xFFEEF4FF),
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            "Total: ${reportData.length} days",
            style: TextStyle(
              fontSize: 11,
              fontFamily: _font,
              fontWeight: FontWeight.w700,
              color: Colors.blue.shade700,
            ),
          ),
          Row(
            children: [
              _badge(
                Colors.green.shade700,
                Colors.green.shade50,
                "$completeCount Complete",
              ),
              const SizedBox(width: 8),
              _badge(
                Colors.orange.shade700,
                Colors.orange.shade50,
                "${reportData.length - completeCount} Incomplete",
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _badge(Color fg, Color bg, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: fg.withOpacity(0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          fontFamily: _font,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }

  // ── Time formatter ───────────────────────────────────────
  String _fmtTime(String raw) {
    if (raw.isEmpty || raw == "null") return "--:--";
    try {
      if (raw.contains("GMT") || raw.contains(",")) {
        final dt = DateFormat(
          "EEE, dd MMM yyyy HH:mm:ss 'GMT'",
          "en_US",
        ).parseUtc(raw).toLocal();
        return DateFormat("HH:mm").format(dt);
      }
      if (raw.contains("T")) {
        return DateFormat("HH:mm").format(DateTime.parse(raw).toLocal());
      }
      final parts = raw.split(":");
      if (parts.length >= 2) {
        return "${parts[0].padLeft(2, '0')}:${parts[1].padLeft(2, '0')}";
      }
      return raw;
    } catch (_) {
      return raw;
    }
  }

  // ── Employee search bottom sheet ─────────────────────────
  void _openEmployeeSearch(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (_) => _EmployeeSearchSheet(
        teamMembers: teamMembers,
        onSelected: (empcode) {
          onEmployeeSelected(empcode);
          Navigator.of(context).pop();
        },
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════
// Employee Search Bottom Sheet
// ════════════════════════════════════════════════════════════
class _EmployeeSearchSheet extends StatefulWidget {
  final List<Map<String, dynamic>> teamMembers;
  final void Function(String) onSelected;

  const _EmployeeSearchSheet({
    required this.teamMembers,
    required this.onSelected,
  });

  @override
  State<_EmployeeSearchSheet> createState() => _EmployeeSearchSheetState();
}

class _EmployeeSearchSheetState extends State<_EmployeeSearchSheet> {
  String query = "";

  @override
  Widget build(BuildContext context) {
    final filtered = widget.teamMembers.where((m) {
      final code = m["value"]?.toString().toLowerCase() ?? "";
      final name = m["label"]?.toString().toLowerCase() ?? "";
      final q = query.toLowerCase();
      return code.contains(q) || name.contains(q);
    }).toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  "Select Employee",
                  style: TextStyle(
                    fontSize: 14,
                    fontFamily: 'ArialCustom',
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1565C0),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: TextField(
                autofocus: true,
                style: const TextStyle(fontSize: 12, fontFamily: 'ArialCustom'),
                decoration: InputDecoration(
                  hintText: "Search by Empcode or Empname",
                  hintStyle: const TextStyle(
                    fontSize: 12,
                    fontFamily: 'ArialCustom',
                  ),
                  prefixIcon: const Icon(Icons.search, size: 20),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: Colors.blue.shade200),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Color(0xFF1565C0)),
                  ),
                ),
                onChanged: (v) => setState(() => query = v),
              ),
            ),
            SizedBox(
              height: 340,
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        "No employee found",
                        style: TextStyle(
                          fontSize: 12,
                          fontFamily: 'ArialCustom',
                          color: Colors.grey.shade600,
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) =>
                          Divider(height: 1, color: Colors.grey.shade200),
                      itemBuilder: (_, i) {
                        final m = filtered[i];
                        final code = m["value"]?.toString() ?? "";
                        final name = m["label"]?.toString() ?? "";
                        return ListTile(
                          dense: true,
                          title: Text(
                            name,
                            style: const TextStyle(
                              fontSize: 12,
                              fontFamily: 'ArialCustom',
                              fontWeight: FontWeight.w600,
                              color: Colors.black87,
                            ),
                          ),

                          trailing: const Icon(
                            Icons.chevron_right,
                            size: 18,
                            color: Color(0xFF1565C0),
                          ),
                          onTap: () => widget.onSelected(code),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

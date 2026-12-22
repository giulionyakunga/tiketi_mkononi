import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:tiketi_mkononi/env.dart';
import 'package:url_launcher/url_launcher.dart';

// ============================================================================
// Helpers & models
// ============================================================================

num _n(dynamic v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);
int _i(dynamic v) => _n(v).toInt();
double _d(dynamic v) => _n(v).toDouble();

final NumberFormat _intFmt = NumberFormat('#,##0');
final NumberFormat _compactFmt = NumberFormat.compact();

String _money(num v) => 'TZS ${_intFmt.format(v.round())}';
String _moneyCompact(num v) => 'TZS ${_compactFmt.format(v)}';

class AnalyticsSummary {
  final int totalConsignments;
  final double totalValue, totalPaid, outstanding, collectionRate;
  final int paidCount, unpaidCount, parcelCount, deliveredCount;
  final double deliveryRate;
  final int activeUsers, inactiveUsers, totalTransporters;
  final double avgPerActiveUser, avgPackageValue;

  AnalyticsSummary.fromJson(Map<String, dynamic> j)
      : totalConsignments = _i(j['total_consignments']),
        totalValue = _d(j['total_package_value']),
        totalPaid = _d(j['total_paid_amount']),
        outstanding = _d(j['outstanding_amount']),
        collectionRate = _d(j['collection_rate']),
        paidCount = _i(j['paid_consignments']),
        unpaidCount = _i(j['unpaid_consignments']),
        parcelCount = _i(j['parcel_count']),
        deliveredCount = _i(j['delivered_count']),
        deliveryRate = _d(j['delivery_rate']),
        activeUsers = _i(j['active_users']),
        inactiveUsers = _i(j['inactive_users']),
        totalTransporters = _i(j['total_transporters']),
        avgPerActiveUser = _d(j['avg_consignments_per_active_user']),
        avgPackageValue = _d(j['avg_package_value']);
}

class AnalyticsComparison {
  final String previousLabel;
  final int previousConsignments;
  final double? consignmentsChange, valueChange, paidChange;
  final int activeUsersChange;

  AnalyticsComparison.fromJson(Map<String, dynamic> j)
      : previousLabel = '${j['previous_month_label'] ?? ''}',
        previousConsignments = _i(j['previous_total_consignments']),
        consignmentsChange = j['consignments_change_pct'] == null ? null : _d(j['consignments_change_pct']),
        valueChange = j['value_change_pct'] == null ? null : _d(j['value_change_pct']),
        paidChange = j['paid_change_pct'] == null ? null : _d(j['paid_change_pct']),
        activeUsersChange = _i(j['active_users_change']);
}

class TopUser {
  final int rank, id;
  final String name, email, phone, role, region, district, senderId;
  final int consignments, paidCount, unpaidCount, parcelCount, deliveredCount;
  final double sharePct, value, paid, outstanding, collectionRate, deliveryRate, avgValue;
  final DateTime? lastActivity;

  TopUser.fromJson(Map<String, dynamic> j)
      : rank = _i(j['rank']),
        id = _i(j['id']),
        name = '${j['name'] ?? ''}',
        email = '${j['email'] ?? ''}',
        phone = '${j['phone_number'] ?? ''}',
        role = '${j['role'] ?? ''}',
        region = '${j['region'] ?? ''}',
        district = '${j['district'] ?? ''}',
        senderId = '${j['sender_id'] ?? ''}',
        consignments = _i(j['total_consignments']),
        paidCount = _i(j['paid_count']),
        unpaidCount = _i(j['unpaid_count']),
        parcelCount = _i(j['parcel_count']),
        deliveredCount = _i(j['delivered_count']),
        sharePct = _d(j['share_pct']),
        value = _d(j['total_value']),
        paid = _d(j['total_paid']),
        outstanding = _d(j['outstanding']),
        collectionRate = _d(j['collection_rate']),
        deliveryRate = _d(j['delivery_rate']),
        avgValue = _d(j['avg_package_value']),
        lastActivity = DateTime.tryParse('${j['last_activity'] ?? ''}')?.toLocal();
}

class DailyPoint {
  final int day, count;
  DailyPoint.fromJson(Map<String, dynamic> j)
      : day = _i(j['day']),
        count = _i(j['count']);
}

class StatusPoint {
  final String status;
  final int count;
  final double pct;
  StatusPoint.fromJson(Map<String, dynamic> j)
      : status = '${j['status'] ?? ''}',
        count = _i(j['count']),
        pct = _d(j['pct']);
}

class RoutePoint {
  final String from, to;
  final int count;
  final double value;
  RoutePoint.fromJson(Map<String, dynamic> j)
      : from = '${j['from'] ?? ''}',
        to = '${j['to'] ?? ''}',
        count = _i(j['count']),
        value = _d(j['total_value']);
}

class InactiveUser {
  final String name, phone, email, role, region;
  InactiveUser.fromJson(Map<String, dynamic> j)
      : name = '${j['name'] ?? ''}',
        phone = '${j['phone_number'] ?? ''}',
        email = '${j['email'] ?? ''}',
        role = '${j['role'] ?? ''}',
        region = '${j['region'] ?? ''}';
}

class UserAnalytics {
  final String month, label;
  final bool isCurrentMonth, isLastMonth;
  final AnalyticsSummary summary;
  final AnalyticsComparison comparison;
  final List<TopUser> topUsers;
  final List<DailyPoint> daily;
  final List<StatusPoint> statuses;
  final List<RoutePoint> routes;
  final List<InactiveUser> inactive;

  UserAnalytics.fromJson(Map<String, dynamic> j)
      : month = '${j['month']}',
        label = '${j['label']}',
        isCurrentMonth = j['is_current_month'] == true,
        isLastMonth = j['is_last_month'] == true,
        summary = AnalyticsSummary.fromJson(Map<String, dynamic>.from(j['summary'] ?? {})),
        comparison = AnalyticsComparison.fromJson(Map<String, dynamic>.from(j['comparison'] ?? {})),
        topUsers = ((j['top_users'] ?? []) as List).map((e) => TopUser.fromJson(Map<String, dynamic>.from(e))).toList(),
        daily = ((j['daily_trend'] ?? []) as List).map((e) => DailyPoint.fromJson(Map<String, dynamic>.from(e))).toList(),
        statuses = ((j['status_breakdown'] ?? []) as List).map((e) => StatusPoint.fromJson(Map<String, dynamic>.from(e))).toList(),
        routes = ((j['top_routes'] ?? []) as List).map((e) => RoutePoint.fromJson(Map<String, dynamic>.from(e))).toList(),
        inactive = ((j['inactive_users'] ?? []) as List).map((e) => InactiveUser.fromJson(Map<String, dynamic>.from(e))).toList();
}

enum _SortBy { consignments, value, collection, delivery }

// ============================================================================
// Page
// ============================================================================

class UserAnalyticsPage extends StatefulWidget {
  final int userId;
  final String token;

  const UserAnalyticsPage({super.key, required this.userId, required this.token});

  @override
  State<UserAnalyticsPage> createState() => _UserAnalyticsPageState();
}

class _UserAnalyticsPageState extends State<UserAnalyticsPage> {
  static const Color _brand = Colors.green;

  late DateTime _month; // first day of selected month
  UserAnalytics? _data;
  bool _loading = true;
  String? _error;

  _SortBy _sortBy = _SortBy.consignments;
  int _topN = 10;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month - 1, 1); // default: last month
    _fetch();
  }

  // --------------------------------------------------------------------------
  // Data
  // --------------------------------------------------------------------------

  String get _monthKey => DateFormat('yyyy-MM').format(_month);

  bool get _isCurrentMonth {
    final now = DateTime.now();
    return _month.year == now.year && _month.month == now.month;
  }

  Future<void> _fetch({bool useDNS = true}) async {
    if (useDNS) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    final Uri uri = useDNS
        ? Uri.parse('${backend_url}api/user_analytics/$_monthKey?limit=100')
        : Uri.parse('${backend_url_with_fallback_ip}user_analytics/$_monthKey?limit=100');

    try {
      final response = await http.get(uri, headers: {
        'Authorization': 'Bearer ${widget.token}',
        'Content-Type': 'application/json',
      }).timeout(const Duration(seconds: 30));

      if (!mounted) return;

      if (response.statusCode == 200) {
        final parsed = UserAnalytics.fromJson(jsonDecode(response.body));
        setState(() {
          _data = parsed;
          _loading = false;
          _error = null;
        });
      } else if (response.statusCode == 401) {
        setState(() => _loading = false);
        _showSessionExpiredDialog();
      } else {
        String msg = 'Failed to load analytics (${response.statusCode})';
        try {
          msg = jsonDecode(response.body)['message'] ?? msg;
        } catch (_) {}
        setState(() {
          _loading = false;
          _error = msg;
        });
      }
    } on SocketException catch (e) {
      final code = e.osError?.errorCode;
      if ((code == 11001 || code == 7) && useDNS) {
        debugPrint('DNS failed, retrying with fallback IP...');
        await _fetch(useDNS: false);
        return;
      }
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not connect to the server. Please check your internet connection.';
      });
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'The request timed out. Please try again.';
      });
    } catch (e) {
      debugPrint('Error fetching user analytics: $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Something went wrong while loading analytics.';
      });
    }
  }

  void _changeMonth(DateTime m) {
    final target = DateTime(m.year, m.month, 1);
    if (target == _month) return;
    setState(() => _month = target);
    _fetch();
  }

  void _showSessionExpiredDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Session Expired'),
        content: const Text('Your session has expired. Please sign in again to continue using the application.'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        actions: [
          TextButton(
            onPressed: () => context.go('/login'),
            child: const Text('Sign In', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  Future<void> _call(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not launch phone app')));
    }
  }

  // --------------------------------------------------------------------------
  // Build
  // --------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('User Analytics', style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _fetch,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _buildMonthSelector(),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading && _data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _data == null) {
      return _buildError();
    }
    final data = _data;
    if (data == null) return const SizedBox.shrink();

    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _fetch,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (_error != null) _buildInlineError(),
              if (data.summary.totalConsignments == 0)
                _buildEmptyMonth(data)
              else ...[
                _buildKpis(data),
                const SizedBox(height: 16),
                _buildInsights(data),
                const SizedBox(height: 16),
                _buildDailyTrend(data),
                const SizedBox(height: 16),
                _buildStatusBreakdown(data),
                const SizedBox(height: 16),
                _buildTopUsersSection(data),
                if (data.routes.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _buildTopRoutes(data),
                ],
              ],
              if (data.inactive.isNotEmpty) ...[
                const SizedBox(height: 16),
                _buildInactiveUsers(data),
              ],
            ],
          ),
        ),
        if (_loading)
          const Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator(minHeight: 3)),
      ],
    );
  }

  // --------------------------------------------------------------------------
  // Month selector
  // --------------------------------------------------------------------------

  Widget _buildMonthSelector() {
    final label = DateFormat('MMMM yyyy').format(_month);
    final now = DateTime.now();
    final lastMonth = DateTime(now.year, now.month - 1, 1);
    String? badge;
    if (_isCurrentMonth) {
      badge = 'Month to date';
    } else if (_month == lastMonth) {
      badge = 'Last month';
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        color: _brand.withOpacity(0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _brand.withOpacity(0.25)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous month',
            icon: const Icon(Icons.chevron_left),
            onPressed: _loading ? null : () => _changeMonth(DateTime(_month.year, _month.month - 1, 1)),
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: _loading ? null : _openMonthPicker,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.calendar_month, size: 18, color: _brand),
                        const SizedBox(width: 6),
                        Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        const Icon(Icons.arrow_drop_down),
                      ],
                    ),
                    if (badge != null)
                      Text(badge, style: TextStyle(fontSize: 11, color: Colors.green[800], fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next month',
            icon: const Icon(Icons.chevron_right),
            onPressed: (_loading || _isCurrentMonth)
                ? null
                : () => _changeMonth(DateTime(_month.year, _month.month + 1, 1)),
          ),
        ],
      ),
    );
  }

  void _openMonthPicker() {
    final now = DateTime.now();
    final months = List.generate(24, (i) => DateTime(now.year, now.month - i, 1));
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey[400], borderRadius: BorderRadius.circular(2))),
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Select month', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: months.length,
                itemBuilder: (_, i) {
                  final m = months[i];
                  final selected = m == _month;
                  return ListTile(
                    leading: Icon(selected ? Icons.check_circle : Icons.circle_outlined, color: selected ? _brand : Colors.grey),
                    title: Text(DateFormat('MMMM yyyy').format(m),
                        style: TextStyle(fontWeight: selected ? FontWeight.bold : FontWeight.normal)),
                    trailing: i == 0
                        ? const Text('Month to date', style: TextStyle(fontSize: 11))
                        : i == 1
                            ? const Text('Last month', style: TextStyle(fontSize: 11))
                            : null,
                    onTap: () {
                      Navigator.pop(ctx);
                      _changeMonth(m);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --------------------------------------------------------------------------
  // KPIs
  // --------------------------------------------------------------------------

  Widget _buildKpis(UserAnalytics data) {
    final s = data.summary;
    final c = data.comparison;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _KpiCard(
                icon: Icons.local_shipping,
                color: Colors.blue,
                title: 'Consignments',
                value: _intFmt.format(s.totalConsignments),
                subtitle: 'Avg ${s.avgPerActiveUser.toStringAsFixed(1)} per user',
                change: c.consignmentsChange,
                changeLabel: 'vs ${c.previousLabel}',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _KpiCard(
                icon: Icons.inventory_2,
                color: Colors.deepPurple,
                title: 'Cargo value',
                value: _moneyCompact(s.totalValue),
                subtitle: 'Avg ${_moneyCompact(s.avgPackageValue)} each',
                change: c.valueChange,
                changeLabel: 'vs ${c.previousLabel}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _KpiCard(
                icon: Icons.payments,
                color: Colors.green,
                title: 'Collected',
                value: _moneyCompact(s.totalPaid),
                subtitle: '${s.collectionRate.toStringAsFixed(1)}% collection rate',
                change: c.paidChange,
                changeLabel: 'vs ${c.previousLabel}',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _KpiCard(
                icon: Icons.groups,
                color: Colors.orange,
                title: 'Active users',
                value: '${s.activeUsers} / ${s.totalTransporters}',
                subtitle: '${s.inactiveUsers} inactive',
                absoluteChange: c.activeUsersChange,
                changeLabel: 'vs ${c.previousLabel}',
              ),
            ),
          ],
        ),
      ],
    );
  }

  // --------------------------------------------------------------------------
  // Insights (auto-generated, decision oriented)
  // --------------------------------------------------------------------------

  Widget _buildInsights(UserAnalytics data) {
    final s = data.summary;
    final insights = <_Insight>[];

    if (data.topUsers.isNotEmpty) {
      final top = data.topUsers.first;
      insights.add(_Insight(
        Icons.emoji_events,
        Colors.amber[800]!,
        '${top.name} led with ${_intFmt.format(top.consignments)} consignments (${top.sharePct.toStringAsFixed(1)}% of all cargo).',
      ));
      final top3 = data.topUsers.take(3).fold<double>(0, (a, u) => a + u.sharePct);
      if (data.topUsers.length >= 3) {
        insights.add(_Insight(
          Icons.pie_chart,
          top3 > 60 ? Colors.red : Colors.blue,
          top3 > 60
              ? 'High concentration: the top 3 users generate ${top3.toStringAsFixed(1)}% of volume. Losing one would hurt.'
              : 'Healthy spread: the top 3 users generate ${top3.toStringAsFixed(1)}% of volume.',
        ));
      }
    }

    if (s.collectionRate < 80) {
      insights.add(_Insight(
        Icons.warning_amber,
        Colors.red,
        'Only ${s.collectionRate.toStringAsFixed(1)}% of cargo value was collected. ${_money(s.outstanding)} is outstanding across ${s.unpaidCount} unpaid consignments.',
      ));
    } else {
      insights.add(_Insight(
        Icons.check_circle,
        Colors.green,
        'Strong collection: ${s.collectionRate.toStringAsFixed(1)}% of cargo value was paid.',
      ));
    }

    if (s.totalTransporters > 0 && s.inactiveUsers > 0) {
      final p = (s.inactiveUsers / s.totalTransporters * 100).toStringAsFixed(0);
      insights.add(_Insight(
        Icons.person_off,
        s.inactiveUsers / s.totalTransporters > 0.4 ? Colors.red : Colors.orange,
        '${s.inactiveUsers} transporters ($p%) registered no cargo this month. Consider follow-up or training.',
      ));
    }

    if (data.daily.isNotEmpty) {
      final peak = data.daily.reduce((a, b) => a.count >= b.count ? a : b);
      if (peak.count > 0) {
        insights.add(_Insight(
          Icons.trending_up,
          Colors.teal,
          'Busiest day: ${DateFormat('d MMM').format(DateTime(_month.year, _month.month, peak.day))} with ${peak.count} consignments.',
        ));
      }
    }

    return _SectionCard(
      title: 'Key insights',
      icon: Icons.lightbulb,
      child: Column(
        children: insights
            .map((i) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(i.icon, size: 20, color: i.color),
                      const SizedBox(width: 10),
                      Expanded(child: Text(i.text, style: const TextStyle(fontSize: 13, height: 1.35))),
                    ],
                  ),
                ))
            .toList(),
      ),
    );
  }

  // --------------------------------------------------------------------------
  // Daily trend chart (no external chart package required)
  // --------------------------------------------------------------------------

  Widget _buildDailyTrend(UserAnalytics data) {
    final days = data.daily;
    final maxV = days.fold<int>(0, (m, d) => math.max(m, d.count));
    final total = days.fold<int>(0, (a, d) => a + d.count);
    final avg = days.isEmpty ? 0 : total / days.length;
    const chartHeight = 120.0;

    return _SectionCard(
      title: 'Daily registrations',
      icon: Icons.bar_chart,
      trailing: Text('Avg ${avg.toStringAsFixed(1)}/day', style: const TextStyle(fontSize: 12)),
      child: Column(
        children: [
          SizedBox(
            height: chartHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: days.map((d) {
                final h = maxV == 0 ? 2.0 : math.max(2.0, chartHeight * d.count / maxV);
                final isPeak = d.count == maxV && maxV > 0;
                return Expanded(
                  child: Tooltip(
                    message: '${DateFormat('d MMM').format(DateTime(_month.year, _month.month, d.day))}: ${d.count}',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          height: h,
                          decoration: BoxDecoration(
                            color: isPeak ? Colors.orange : _brand.withOpacity(d.count == 0 ? 0.15 : 0.75),
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: days
                .map((d) => Expanded(
                      child: Center(
                        child: Text(
                          (d.day == 1 || d.day % 5 == 0) ? '${d.day}' : '',
                          style: const TextStyle(fontSize: 9),
                        ),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Container(width: 10, height: 10, color: Colors.orange),
              const SizedBox(width: 4),
              const Text('Peak day', style: TextStyle(fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------------------
  // Status breakdown
  // --------------------------------------------------------------------------

  static const Map<String, Color> _statusColors = {
    'RECEIVED_AT_ORIGIN': Colors.blue,
    'IN_TRANSIT': Colors.orange,
    'RECEIVED_AT_DESTINATION': Colors.purple,
    'DELIVERED': Colors.green,
  };

  String _statusLabel(String s) =>
      s.split('_').map((w) => w.isEmpty ? w : '${w[0]}${w.substring(1).toLowerCase()}').join(' ');

  Widget _buildStatusBreakdown(UserAnalytics data) {
    final statuses = data.statuses;
    if (statuses.isEmpty) return const SizedBox.shrink();
    final s = data.summary;

    return _SectionCard(
      title: 'Cargo status & payments',
      icon: Icons.fact_check,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 14,
              child: Row(
                children: statuses
                    .map((st) => Expanded(
                          flex: math.max(st.count, 1),
                          child: Container(color: _statusColors[st.status] ?? Colors.grey),
                        ))
                    .toList(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: statuses
                .map((st) => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(color: _statusColors[st.status] ?? Colors.grey, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 6),
                        Text('${_statusLabel(st.status)}: ${st.count} (${st.pct.toStringAsFixed(0)}%)',
                            style: const TextStyle(fontSize: 12)),
                      ],
                    ))
                .toList(),
          ),
          const Divider(height: 28),
          Row(
            children: [
              Expanded(child: _MiniStat(label: 'Paid', value: '${s.paidCount}', color: Colors.green)),
              Expanded(child: _MiniStat(label: 'Unpaid', value: '${s.unpaidCount}', color: Colors.red)),
              Expanded(child: _MiniStat(label: 'Parcels', value: '${s.parcelCount}', color: Colors.blue)),
              Expanded(child: _MiniStat(label: 'Delivered', value: '${s.deliveryRate.toStringAsFixed(0)}%', color: Colors.teal)),
            ],
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------------------
  // Top users
  // --------------------------------------------------------------------------

  List<TopUser> _sortedUsers(UserAnalytics data) {
    final list = [...data.topUsers];
    switch (_sortBy) {
      case _SortBy.consignments:
        list.sort((a, b) => b.consignments.compareTo(a.consignments));
        break;
      case _SortBy.value:
        list.sort((a, b) => b.value.compareTo(a.value));
        break;
      case _SortBy.collection:
        list.sort((a, b) => b.collectionRate.compareTo(a.collectionRate));
        break;
      case _SortBy.delivery:
        list.sort((a, b) => b.deliveryRate.compareTo(a.deliveryRate));
        break;
    }
    return list.take(_topN).toList();
  }

  Widget _buildTopUsersSection(UserAnalytics data) {
    final users = _sortedUsers(data);
    final maxCount = data.topUsers.fold<int>(1, (m, u) => math.max(m, u.consignments));

    return _SectionCard(
      title: 'Top users',
      icon: Icons.leaderboard,
      trailing: DropdownButton<int>(
        value: _topN,
        underline: const SizedBox.shrink(),
        isDense: true,
        items: const [5, 10, 20, 50, 100, 250, 500]
            .map((n) => DropdownMenuItem(value: n, child: Text('Top $n', style: const TextStyle(fontSize: 13))))
            .toList(),
        onChanged: (v) => setState(() => _topN = v ?? 10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _sortChip('Consignments', _SortBy.consignments),
                _sortChip('Cargo value', _SortBy.value),
                _sortChip('Collection %', _SortBy.collection),
                _sortChip('Delivery %', _SortBy.delivery),
              ],
            ),
          ),
          const SizedBox(height: 8),
          ...List.generate(users.length, (i) => _buildUserTile(users[i], i + 1, maxCount)),
        ],
      ),
    );
  }

  Widget _sortChip(String label, _SortBy value) {
    final selected = _sortBy == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label, style: TextStyle(fontSize: 12, color: selected ? Colors.white : null)),
        selected: selected,
        selectedColor: _brand,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        onSelected: (_) => setState(() => _sortBy = value),
      ),
    );
  }

  Color _rankColor(int rank) {
    switch (rank) {
      case 1:
        return Colors.amber[700]!;
      case 2:
        return Colors.blueGrey[400]!;
      case 3:
        return Colors.brown[400]!;
      default:
        return Colors.grey[600]!;
    }
  }

  Widget _buildUserTile(TopUser u, int displayRank, int maxCount) {
    final progress = maxCount == 0 ? 0.0 : u.consignments / maxCount;

    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.withOpacity(0.25)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          leading: CircleAvatar(
            radius: 16,
            backgroundColor: _rankColor(displayRank),
            child: Text('$displayRank', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
          ),
          title: Text(u.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    backgroundColor: Colors.grey.withOpacity(0.2),
                    valueColor: const AlwaysStoppedAnimation(_brand),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_intFmt.format(u.consignments)} consignments · ${u.sharePct.toStringAsFixed(1)}% share · ${_moneyCompact(u.value)}',
                  style: const TextStyle(fontSize: 11),
                ),
              ],
            ),
          ),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _StatChip(Icons.payments, 'Paid', _moneyCompact(u.paid), Colors.green),
                _StatChip(Icons.money_off, 'Outstanding', _moneyCompact(u.outstanding), Colors.red),
                _StatChip(Icons.percent, 'Collection', '${u.collectionRate.toStringAsFixed(0)}%', Colors.teal),
                _StatChip(Icons.check_circle, 'Delivered', '${u.deliveredCount} (${u.deliveryRate.toStringAsFixed(0)}%)', Colors.blue),
                _StatChip(Icons.inventory, 'Parcels', '${u.parcelCount}', Colors.indigo),
                _StatChip(Icons.receipt_long, 'Unpaid', '${u.unpaidCount}', Colors.orange),
                _StatChip(Icons.sell, 'Avg value', _moneyCompact(u.avgValue), Colors.purple),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.place, size: 14),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    [u.district, u.region].where((e) => e.isNotEmpty).join(', '),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                Text(u.role.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
              ],
            ),
            if (u.senderId.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    const Icon(Icons.badge_outlined, size: 14),
                    const SizedBox(width: 4),
                    Text('Sender ID: ${u.senderId}',
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),

            if (u.lastActivity != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    const Icon(Icons.schedule, size: 14),
                    const SizedBox(width: 4),
                    Text('Last registration: ${DateFormat('dd MMM yyyy, HH:mm').format(u.lastActivity!)}',
                        style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.phone, size: 14),
                label: Text(u.phone, style: const TextStyle(fontSize: 12)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => _call(u.phone),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --------------------------------------------------------------------------
  // Routes & inactive users
  // --------------------------------------------------------------------------

  Widget _buildTopRoutes(UserAnalytics data) {
    final maxCount = data.routes.fold<int>(1, (m, r) => math.max(m, r.count));
    return _SectionCard(
      title: 'Busiest routes',
      icon: Icons.alt_route,
      child: Column(
        children: data.routes
            .map((r) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text('${r.from}  →  ${r.to}',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                          ),
                          Text('${r.count}', style: const TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: r.count / maxCount,
                          minHeight: 5,
                          backgroundColor: Colors.grey.withOpacity(0.2),
                          valueColor: const AlwaysStoppedAnimation(Colors.blue),
                        ),
                      ),
                      Text('Value ${_moneyCompact(r.value)}', style: const TextStyle(fontSize: 11)),
                    ],
                  ),
                ))
            .toList(),
      ),
    );
  }

  Widget _buildInactiveUsers(UserAnalytics data) {
    return _SectionCard(
      title: 'No registrations this month (${data.inactive.length})',
      icon: Icons.person_off,
      child: Column(
        children: data.inactive
            .map((u) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: Colors.grey[300],
                    child: Text(u.name.isEmpty ? '?' : u.name[0].toUpperCase(),
                        style: const TextStyle(color: Colors.black87)),
                  ),
                  title: Text(u.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  subtitle: Text([u.role, u.region].where((e) => e.isNotEmpty).join(' · '), style: const TextStyle(fontSize: 11)),
                  trailing: IconButton(
                    icon: Icon(Icons.phone, color: Colors.green[800], size: 20),
                    onPressed: () => _call(u.phone),
                  ),
                ))
            .toList(),
      ),
    );
  }

  // --------------------------------------------------------------------------
  // Empty / error states
  // --------------------------------------------------------------------------

  Widget _buildEmptyMonth(UserAnalytics data) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          Icon(Icons.inbox, size: 64, color: Colors.grey[400]),
          const SizedBox(height: 12),
          Text('No cargo registered in ${data.label}',
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          const Text('Try selecting a different month.'),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off, size: 56, color: Colors.grey[500]),
            const SizedBox(height: 12),
            Text(_error ?? 'Something went wrong', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
              onPressed: _fetch,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInlineError() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.red.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(_error!, style: const TextStyle(fontSize: 12))),
        ],
      ),
    );
  }
}

// ============================================================================
// Reusable widgets
// ============================================================================

class _Insight {
  final IconData icon;
  final Color color;
  final String text;
  _Insight(this.icon, this.color, this.text);
}

class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;
  final Widget? trailing;

  const _SectionCard({required this.title, required this.icon, required this.child, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 3,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: Colors.green[700]),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title, value, subtitle, changeLabel;
  final double? change; // percentage change; null with absoluteChange == null => no badge
  final int? absoluteChange;

  const _KpiCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.changeLabel,
    this.change,
    this.absoluteChange,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 3,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(8)),
                  child: Icon(icon, size: 18, color: color),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
              ],
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 2),
            Text(subtitle, style: const TextStyle(fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 8),
            _buildChange(),
          ],
        ),
      ),
    );
  }

  Widget _buildChange() {
    if (absoluteChange != null) {
      final up = absoluteChange! > 0, flat = absoluteChange == 0;
      return _badge(
        flat ? Colors.grey : (up ? Colors.green : Colors.red),
        flat ? Icons.remove : (up ? Icons.arrow_upward : Icons.arrow_downward),
        flat ? 'No change' : '${up ? '+' : ''}$absoluteChange',
      );
    }
    if (change == null) {
      return _badge(Colors.blue, Icons.fiber_new, 'New activity');
    }
    final up = change! > 0, flat = change == 0;
    return _badge(
      flat ? Colors.grey : (up ? Colors.green : Colors.red),
      flat ? Icons.remove : (up ? Icons.arrow_upward : Icons.arrow_downward),
      '${up ? '+' : ''}${change!.toStringAsFixed(1)}%',
    );
  }

  Widget _badge(Color c, IconData i, String text) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(color: c.withOpacity(0.15), borderRadius: BorderRadius.circular(8)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(i, size: 12, color: c),
              const SizedBox(width: 2),
              Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: c)),
            ],
          ),
        ),
        const SizedBox(width: 4),
        Expanded(child: Text(changeLabel, style: const TextStyle(fontSize: 9), overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label, value;
  final Color color;
  const _MiniStat({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}

class _StatChip extends StatelessWidget {
  final IconData icon;
  final String label, value;
  final Color color;
  const _StatChip(this.icon, this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text('$label: ', style: const TextStyle(fontSize: 11)),
          Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }
}

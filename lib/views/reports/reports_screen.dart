import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../viewmodels/auth_viewmodel.dart';
import '../../viewmodels/reports_viewmodel.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  int _touchedPieIndex = -1;

  static const List<Color> _chartPalette = [
    Color(0xFF1E88E5), // Blue
    Color(0xFF00BFA5), // Teal
    Color(0xFFFFA726), // Amber/Orange
    Color(0xFF8E24AA), // Purple
    Color(0xFFEF5350), // Coral Red
    Color(0xFF5C6BC0), // Indigo
    Color(0xFFEC407A), // Pink
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.read<AuthViewModel>().isManager) {
        context.read<ReportsViewModel>().loadReports();
      }
    });
  }

  Future<void> _pickDateRange(BuildContext context) async {
    final vm = context.read<ReportsViewModel>();
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: (vm.startDate != null && vm.endDate != null)
          ? DateTimeRange(start: vm.startDate!, end: vm.endDate!)
          : null,
    );
    if (!mounted) return;
    if (picked != null) {
      vm.setDateRange(picked.start, picked.end);
    }
  }

  Future<void> _exportCSV() async {
    final messenger = ScaffoldMessenger.of(context);
    final path = await context.read<ReportsViewModel>().exportToCSV();
    if (!mounted) return;
    if (path != null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Report exported to: $path'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String _formatCompactEgp(double value) {
    if (value >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(2)}M';
    }
    if (value >= 1000) {
      return '${(value / 1000).toStringAsFixed(1)}K';
    }
    return value.toStringAsFixed(0);
  }

  String _formatCurrency(double value) {
    return 'EGP ${NumberFormat('#,##0').format(value.round())}';
  }

  @override
  Widget build(BuildContext context) {
    final isManager = context.watch<AuthViewModel>().isManager;
    if (!isManager) {
      return _buildRestrictedScreen(context);
    }

    final vm = context.watch<ReportsViewModel>();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Reports & Analytics',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.download_rounded),
            tooltip: 'Export CSV',
            onPressed: vm.movementHistory.isNotEmpty ? _exportCSV : null,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => context.read<ReportsViewModel>().loadReports(),
        child: vm.isLoading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildKpiSummaryStrip(context, vm),
                    const SizedBox(height: 16),

                    // 1. Asset Distribution Donut Chart Card
                    _buildAnalyticsCard(
                      context: context,
                      icon: Icons.donut_large_rounded,
                      title: 'Asset Distribution by Category',
                      subtitle: 'Tap any slice or category to inspect share',
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${vm.categoryStockValue.length} Categories',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      child: _buildCategoryDonutSection(context, vm),
                    ),
                    const SizedBox(height: 16),

                    // 2. 7-Day Stock Flow Bar Chart Card
                    _buildAnalyticsCard(
                      context: context,
                      icon: Icons.bar_chart_rounded,
                      title: '7-Day Stock Flow (IN vs. OUT)',
                      subtitle: 'Daily unit volume over the past 7 days',
                      trailing: _buildFlowLegend(),
                      child: _buildStockFlowBarChart(context, vm),
                    ),
                    const SizedBox(height: 16),

                    // 3. Fastest-Moving Products Card
                    _buildAnalyticsCard(
                      context: context,
                      icon: Icons.trending_up_rounded,
                      title: 'Fastest-Moving Products',
                      subtitle: 'Top products by outgoing unit volume',
                      child: _buildFastestMovingSection(context, vm),
                    ),
                    const SizedBox(height: 24),

                    // 4. Movement Ledger Header + Date Range Filter
                    _buildLedgerHeader(context, vm),
                    const SizedBox(height: 8),
                    _buildMovementLedgerList(context, vm),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildRestrictedScreen(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Reports & Analytics')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: theme.colorScheme.error.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.lock_outline_rounded,
                  size: 56,
                  color: theme.colorScheme.error,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Manager Access Required',
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Reports & Analytics data is restricted to Manager accounts.',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.hintColor),
                textAlign: TextAlign.center,
              ),
              if (Navigator.canPop(context)) ...[
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.arrow_back_rounded),
                  label: const Text('Go Back'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKpiSummaryStrip(BuildContext context, ReportsViewModel vm) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: _buildMiniKpi(
            context: context,
            label: 'Total Inventory',
            value: 'EGP ${_formatCompactEgp(vm.totalStockValue)}',
            icon: Icons.account_balance_wallet_rounded,
            accent: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildMiniKpi(
            context: context,
            label: 'Movements',
            value: '${vm.movementHistory.length}',
            icon: Icons.receipt_long_rounded,
            accent: theme.colorScheme.secondary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildMiniKpi(
            context: context,
            label: 'Units Moved',
            value: NumberFormat.compact().format(vm.totalUnitsMoved),
            icon: Icons.inventory_2_rounded,
            accent: const Color(0xFFFFA726),
          ),
        ),
      ],
    );
  }

  Widget _buildMiniKpi({
    required BuildContext context,
    required String label,
    required String value,
    required IconData icon,
    required Color accent,
  }) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: accent),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAnalyticsCard({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    Widget? trailing,
    required Widget child,
  }) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 20, color: theme.colorScheme.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: theme.hintColor),
                      ),
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  trailing,
                ],
              ],
            ),
            const SizedBox(height: 20),
            child,
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryDonutSection(
      BuildContext context, ReportsViewModel vm) {
    if (vm.categoryStockValue.isEmpty) {
      return _buildEmptyState(
        context,
        'Record an IN stock movement to see the category asset breakdown.',
      );
    }

    final entries = vm.categoryStockValue.entries.toList();
    final totalValue = vm.totalStockValue;
    if (_touchedPieIndex >= entries.length) {
      _touchedPieIndex = -1;
    }

    final selectedEntry =
        (_touchedPieIndex >= 0 && _touchedPieIndex < entries.length)
            ? entries[_touchedPieIndex]
            : null;
    final selectedPct = (selectedEntry != null && totalValue > 0)
        ? (selectedEntry.value / totalValue * 100)
        : 0.0;

    final chartWidget = SizedBox(
      height: 210,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PieChart(
            PieChartData(
              pieTouchData: PieTouchData(
                touchCallback: (FlTouchEvent event, pieTouchResponse) {
                  if (!event.isInterestedForInteractions ||
                      pieTouchResponse == null ||
                      pieTouchResponse.touchedSection == null) {
                    return;
                  }
                  final index =
                      pieTouchResponse.touchedSection!.touchedSectionIndex;
                  if (event is FlTapUpEvent) {
                    setState(() {
                      _touchedPieIndex = (_touchedPieIndex == index) ? -1 : index;
                    });
                  }
                },
              ),
              borderData: FlBorderData(show: false),
              sectionsSpace: 3,
              centerSpaceRadius: 60,
              startDegreeOffset: -90,
              sections: List.generate(entries.length, (i) {
                final entry = entries[i];
                final isTouched = i == _touchedPieIndex;
                final pct = totalValue > 0 ? (entry.value / totalValue) * 100 : 0;
                final color = _chartPalette[i % _chartPalette.length];

                return PieChartSectionData(
                  value: entry.value,
                  color: color,
                  radius: isTouched ? 38 : 30,
                  title: pct >= 10 ? '${pct.toStringAsFixed(0)}%' : '',
                  titleStyle: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                );
              }),
            ),
          ),
          SizedBox(
            width: 108,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  selectedEntry?.key ?? 'Total Value',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).hintColor,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'EGP ${_formatCompactEgp(selectedEntry?.value ?? totalValue)}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (selectedEntry != null)
                  Text(
                    '${selectedPct.toStringAsFixed(1)}%',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: _chartPalette[_touchedPieIndex % _chartPalette.length],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    final legendWidget = Column(
      children: List.generate(entries.length, (i) {
        final entry = entries[i];
        final color = _chartPalette[i % _chartPalette.length];
        final ratio = totalValue > 0 ? (entry.value / totalValue) : 0.0;
        final pct = ratio * 100;
        final isSelected = i == _touchedPieIndex;

        return InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () {
            setState(() {
              _touchedPieIndex = isSelected ? -1 : i;
            });
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            margin: const EdgeInsets.only(bottom: 6),
            decoration: BoxDecoration(
              color: isSelected
                  ? color.withValues(alpha: 0.12)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: isSelected
                  ? Border.all(color: color.withValues(alpha: 0.45))
                  : null,
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        entry.key,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${pct.toStringAsFixed(1)}%',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: color,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _formatCurrency(entry.value),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: ratio.clamp(0.0, 1.0),
                    minHeight: 5,
                    backgroundColor:
                        Theme.of(context).dividerColor.withValues(alpha: 0.15),
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth > 620) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(flex: 4, child: chartWidget),
              const SizedBox(width: 20),
              Expanded(flex: 5, child: legendWidget),
            ],
          );
        }
        return Column(
          children: [
            chartWidget,
            const SizedBox(height: 16),
            legendWidget,
          ],
        );
      },
    );
  }

  Widget _buildFlowLegend() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _legendDot(const Color(0xFF00BFA5), 'IN'),
        const SizedBox(width: 10),
        _legendDot(const Color(0xFFEF5350), 'OUT'),
      ],
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  Widget _buildStockFlowBarChart(BuildContext context, ReportsViewModel vm) {
    final flow = vm.dailyStockFlow;
    final hasAnyFlow = flow.any((d) => d.inQty > 0 || d.outQty > 0);
    if (!hasAnyFlow) {
      return _buildEmptyState(
        context,
        'No stock movements in the last 7 days.',
      );
    }

    int maxVal = 0;
    for (final d in flow) {
      maxVal = math.max(maxVal, math.max(d.inQty, d.outQty));
    }
    final double maxY = math.max(5.0, (maxVal * 1.25).ceilToDouble());
    final double interval = math.max(1.0, (maxY / 4).ceilToDouble());

    return SizedBox(
      height: 200,
      child: BarChart(
        BarChartData(
          maxY: maxY,
          alignment: BarChartAlignment.spaceAround,
          barTouchData: BarTouchData(
            enabled: true,
            touchTooltipData: BarTouchTooltipData(
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                final item = flow[group.x.toInt()];
                final typeLabel = rodIndex == 0 ? 'IN' : 'OUT';
                return BarTooltipItem(
                  '${item.label} ($typeLabel)\n${rod.toY.toInt()} units',
                  const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                );
              },
            ),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 34,
                interval: interval,
                getTitlesWidget: (value, meta) {
                  if (value == 0) return const SizedBox.shrink();
                  return Text(
                    value.toInt().toString(),
                    style: TextStyle(
                      fontSize: 10,
                      color: Theme.of(context).hintColor,
                    ),
                  );
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 24,
                getTitlesWidget: (value, meta) {
                  final idx = value.toInt();
                  if (idx < 0 || idx >= flow.length) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 6.0),
                    child: Text(
                      flow[idx].label,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).hintColor,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: interval,
            getDrawingHorizontalLine: (value) => FlLine(
              color: Theme.of(context).dividerColor.withValues(alpha: 0.2),
              strokeWidth: 1,
            ),
          ),
          borderData: FlBorderData(show: false),
          barGroups: List.generate(flow.length, (i) {
            final d = flow[i];
            return BarChartGroupData(
              x: i,
              barsSpace: 4,
              barRods: [
                BarChartRodData(
                  toY: d.inQty.toDouble(),
                  color: const Color(0xFF00BFA5),
                  width: 10,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(4)),
                ),
                BarChartRodData(
                  toY: d.outQty.toDouble(),
                  color: const Color(0xFFEF5350),
                  width: 10,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(4)),
                ),
              ],
            );
          }),
        ),
      ),
    );
  }

  Widget _buildFastestMovingSection(
      BuildContext context, ReportsViewModel vm) {
    if (vm.fastestMoving.isEmpty) {
      return _buildEmptyState(
        context,
        'No stock-out movements yet. Record OUT movements to see top movers.',
      );
    }

    final int maxOut = vm.fastestMoving
        .map<int>((item) => (item['total_out'] as num?)?.toInt() ?? 0)
        .fold<int>(1, (a, b) => math.max(a, b));

    return Column(
      children: List.generate(vm.fastestMoving.length, (index) {
        final item = vm.fastestMoving[index];
        final name = item['name']?.toString() ?? 'Product';
        final qty = (item['total_out'] as num?)?.toInt() ?? 0;
        final ratio = maxOut > 0 ? qty / maxOut : 0.0;
        final color = _chartPalette[index % _chartPalette.length];

        return Padding(
          padding: EdgeInsets.only(
              bottom: index == vm.fastestMoving.length - 1 ? 0 : 12.0),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '#${index + 1}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    '$qty units out',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: ratio.clamp(0.0, 1.0),
                  minHeight: 6,
                  backgroundColor:
                      Theme.of(context).dividerColor.withValues(alpha: 0.15),
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildLedgerHeader(BuildContext context, ReportsViewModel vm) {
    final hasFilter = vm.startDate != null && vm.endDate != null;
    final fmt = DateFormat('MMM d');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Movement Ledger',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            TextButton.icon(
              icon: const Icon(Icons.date_range_rounded, size: 18),
              label: const Text('Filter Dates'),
              onPressed: () => _pickDateRange(context),
            ),
          ],
        ),
        if (hasFilter)
          Padding(
            padding: const EdgeInsets.only(top: 4.0, bottom: 4.0),
            child: InputChip(
              avatar: const Icon(Icons.calendar_today, size: 14),
              label: Text(
                '${fmt.format(vm.startDate!)} – ${fmt.format(vm.endDate!)}',
              ),
              onDeleted: () => vm.clearDateRange(),
            ),
          ),
      ],
    );
  }

  Widget _buildMovementLedgerList(BuildContext context, ReportsViewModel vm) {
    if (vm.movementHistory.isEmpty) {
      return _buildEmptyState(
        context,
        'No movements recorded yet in this date range.',
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: vm.movementHistory.length,
      itemBuilder: (context, index) {
        final move = vm.movementHistory[index];
        final rawTime = move['timestamp']?.toString() ?? '';
        final displayTime = rawTime.length >= 16
            ? rawTime.substring(0, 16).replaceAll('T', ' ')
            : rawTime;

        final type = move['movement_type']?.toString() ?? '';
        Color iconColor;
        IconData iconData;
        if (type == 'IN') {
          iconColor = const Color(0xFF00BFA5);
          iconData = Icons.call_received_rounded;
        } else if (type == 'OUT') {
          iconColor = const Color(0xFFEF5350);
          iconData = Icons.call_made_rounded;
        } else {
          iconColor = const Color(0xFF1E88E5);
          iconData = Icons.sync_alt_rounded;
        }

        return Card(
          margin: const EdgeInsets.only(bottom: 10.0),
          child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(iconData, color: iconColor),
            ),
            title: Text(
              '${move['product_name'] ?? 'Product'}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4.0),
              child: Text(
                '$type • $displayTime\nBy ${move['user_name'] ?? 'Staff'}',
                style: const TextStyle(height: 1.35),
              ),
            ),
            trailing: Text(
              '${move['quantity']} U',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
                color: iconColor,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyState(BuildContext context, String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20.0),
      child: Center(
        child: Column(
          children: [
            Icon(
              Icons.analytics_outlined,
              size: 40,
              color: Theme.of(context).hintColor.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

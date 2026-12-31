import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import 'custom_loader.dart';

class TokenPriceChart extends StatefulWidget {
  final List<Map<String, dynamic>>
      priceData; // format: {timestamp, value} or similar?
  // GeckoTerminal OHLCV is usually [timestamp, open, high, low, close, volume]
  // Let's assume we pass a list of points for a simple line chart first, or candles if possible.
  // For simplicity and "wow" factor, a smooth line chart with gradient fill is often best for mobile.
  // Let's pass list of {time, price}

  final String timeframe;
  final Function(String) onTimeframeChanged;
  final bool isLoading;

  const TokenPriceChart({
    super.key,
    required this.priceData,
    required this.timeframe,
    required this.onTimeframeChanged,
    this.isLoading = false,
  });

  @override
  State<TokenPriceChart> createState() => _TokenPriceChartState();
}

class _TokenPriceChartState extends State<TokenPriceChart> {
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildTimeframeSelector(),
        const SizedBox(height: 16),
        Container(
          height: 400,
          padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 0),
          child: widget.isLoading
              ? const Center(child: CustomLoader(width: 40, height: 40))
              : widget.priceData.isEmpty
                  ? const Center(
                      child: Text('No chart data available',
                          style: TextStyle(color: Colors.white54)))
                  : _buildChart(),
        ),
      ],
    );
  }

  Widget _buildTimeframeSelector() {
    final timeframes = ['5m', '1h', '1d', '1w', '1m'];
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: AppTheme.spaceCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.glassBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: timeframes.map((tf) {
          final isSelected = widget.timeframe == tf;
          return Expanded(
            child: GestureDetector(
              onTap: () => widget.onTimeframeChanged(tf),
              behavior: HitTestBehavior.opaque,
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppTheme.neonPurple.withValues(alpha: 0.2)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  tf.toUpperCase(),
                  style: TextStyle(
                    color: isSelected ? AppTheme.neonPurple : Colors.grey[400],
                    fontWeight:
                        isSelected ? FontWeight.bold : FontWeight.normal,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildChart() {
    // Process data: Assumes priceData is normalized list of {'time': int, 'price': double}
    // We need to ensure data is sorted by time.

    // Find min and max for Y axis scaling
    double minPrice = double.infinity;
    double maxPrice = double.negativeInfinity;

    final points = <FlSpot>[];

    for (var i = 0; i < widget.priceData.length; i++) {
      final entry = widget.priceData[i];
      final price = (entry['price'] as num).toDouble();

      // Use index as X for equal spacing, or timestamp for relative spacing.
      // For line charts, index is often smoother if gaps are handled or negligible.
      // Let's use timestamp but normalized to start from 0?
      // No, using index is safer for drawing if we just want to show the trend.
      // But to show dates on bottom, timestamp is needed.
      // Let's use simple index X for now and custom tooltips.

      if (price < minPrice) minPrice = price;
      if (price > maxPrice) maxPrice = price;

      points.add(FlSpot(i.toDouble(), price));
    }

    // Add some padding to Y axis
    // Add some padding to Y axis
    final range = maxPrice - minPrice;
    final buffer =
        range == 0 ? maxPrice * 0.01 : range * 0.1; // 10% buffer, or 1% if flat
    final minY = minPrice - buffer;
    final maxY = maxPrice + buffer;
    final interval = (maxY - minY) / 4;

    return LineChart(
      LineChartData(
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval:
              interval == 0 ? 1 : interval, // Prevent 0 interval
          getDrawingHorizontalLine: (value) {
            return FlLine(
              color: Colors.white.withValues(alpha: 0.05),
              strokeWidth: 1,
            );
          },
        ),
        titlesData: FlTitlesData(
          show: true,
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 30,
              interval: (points.length / 5).floorToDouble() == 0
                  ? 1
                  : (points.length / 5).floorToDouble(),
              getTitlesWidget: (value, meta) {
                final index = value.toInt();
                if (index < 0 || index >= widget.priceData.length) {
                  return const SizedBox();
                }
                final data = widget.priceData[index];
                final timestamp = data['time'] as int;
                final date = DateTime.fromMillisecondsSinceEpoch(timestamp);

                String text;
                switch (widget.timeframe) {
                  case '5m':
                  case '1h':
                    text = DateFormat('HH:mm').format(date);
                    break;
                  case '1d':
                    text = DateFormat('HH:mm').format(date);
                    break;
                  case '1w':
                    text = DateFormat('MM/dd').format(date);
                    break;
                  case '1m':
                    text = DateFormat('MM/dd').format(date);
                    break;
                  default:
                    text = '';
                }

                return Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: Text(
                    text,
                    style: TextStyle(
                      color: Colors.grey[600],
                      fontSize: 10,
                    ),
                  ),
                );
              },
            ),
          ),
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
        ),
        borderData: FlBorderData(show: false),
        minX: 0,
        maxX: (points.length - 1).toDouble(),
        minY: minY,
        maxY: maxY,
        lineBarsData: [
          LineChartBarData(
            spots: points,
            isCurved: true,
            color: AppTheme.neonPurple,
            barWidth: 2,
            isStrokeCapRound: true,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                colors: [
                  AppTheme.neonPurple.withValues(alpha: 0.2),
                  AppTheme.neonPurple.withValues(alpha: 0.0),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
        ],
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (touchedSpot) => AppTheme.spaceCard,
            tooltipBorder: const BorderSide(color: AppTheme.glassBorder),
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                final index = spot.x.toInt();
                if (index >= 0 && index < widget.priceData.length) {
                  final data = widget.priceData[index];
                  final timestamp = data['time'] as int;
                  final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
                  final dateStr = DateFormat('MM/dd HH:mm').format(date);

                  return LineTooltipItem(
                    '$dateStr\n\$${spot.y.toStringAsFixed(spot.y < 0.01 ? 8 : 4)}',
                    const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  );
                }

                return LineTooltipItem(
                  '\$${spot.y.toStringAsFixed(spot.y < 0.01 ? 8 : 4)}',
                  const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold),
                );
              }).toList();
            },
          ),
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import 'features/cloud_exports/cloud_exports_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/device_lab/device_lab_screen.dart';
import 'features/pricing_report/pricing_report_screen.dart';
import 'features/tracker_monitor/tracker_monitor_screen.dart';
import 'state/app_controller.dart';
import 'ui/theme/app_theme.dart';

/// Root Material 3 application shell for "Know My Price".
class KnowMyPriceApp extends StatefulWidget {
  const KnowMyPriceApp({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  State<KnowMyPriceApp> createState() => _KnowMyPriceAppState();
}

class _KnowMyPriceAppState extends State<KnowMyPriceApp> {
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  int _selectedIndex = 0;

  static const _tabTitles = <String>[
    'Know My Price',
    '訊號實驗室',
    '追蹤揭露',
    '巨頭檔案',
    '定價報告',
  ];

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant KnowMyPriceApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    final err = widget.controller.errorMessage;
    final status = widget.controller.statusMessage;
    if (err == null && status == null) return;

    widget.controller.clearMessages();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final messenger = _messengerKey.currentState;
      if (messenger == null) return;
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                err != null
                    ? Icons.error_outline_rounded
                    : Icons.check_circle_outline_rounded,
                size: 18,
                color: err != null ? AppTheme.riskHigh : AppTheme.riskLow,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(err ?? status ?? '')),
            ],
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    });
  }

  void _navigateToTab(int index) {
    if (index < 0 || index >= _tabTitles.length) return;
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Know My Price',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme(),
      scaffoldMessengerKey: _messengerKey,
      home: AnimatedBuilder(
        animation: widget.controller,
        builder: (context, _) {
          final isDemo = widget.controller.isDemoMode;
          return Scaffold(
            appBar: AppBar(
              title: Row(
                children: [
                  const Icon(
                    Icons.price_check_rounded,
                    color: AppTheme.accentSky,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _tabTitles[_selectedIndex],
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              actions: [
                if (isDemo)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.riskMedium.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppTheme.riskMedium.withValues(alpha: 0.5),
                        ),
                      ),
                      child: const Text(
                        '示範',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.riskMedium,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            body: SafeArea(
              child: IndexedStack(
                index: _selectedIndex,
                children: [
                  DashboardScreen(
                    controller: widget.controller,
                    onNavigateTab: _navigateToTab,
                  ),
                  DeviceLabScreen(controller: widget.controller),
                  TrackerMonitorScreen(controller: widget.controller),
                  CloudExportsScreen(controller: widget.controller),
                  PricingReportScreen(controller: widget.controller),
                ],
              ),
            ),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _selectedIndex,
              onDestinationSelected: _navigateToTab,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  selectedIcon: Icon(Icons.dashboard_rounded),
                  label: '總覽',
                ),
                NavigationDestination(
                  icon: Icon(Icons.memory_outlined),
                  selectedIcon: Icon(Icons.memory_rounded),
                  label: '訊號',
                ),
                NavigationDestination(
                  icon: Icon(Icons.radar_outlined),
                  selectedIcon: Icon(Icons.radar_rounded),
                  label: '追蹤',
                ),
                NavigationDestination(
                  icon: Icon(Icons.cloud_download_outlined),
                  selectedIcon: Icon(Icons.cloud_download_rounded),
                  label: '巨頭',
                ),
                NavigationDestination(
                  icon: Icon(Icons.assignment_outlined),
                  selectedIcon: Icon(Icons.assignment_rounded),
                  label: '報告',
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

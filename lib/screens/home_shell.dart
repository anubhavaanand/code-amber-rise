import 'package:flutter/cupertino.dart';
import 'package:isar/isar.dart';

import '../theme/app_theme.dart';
import '../widgets/rise_ui.dart';
import 'alarms_tab.dart';
import 'sleep_tab.dart';
import 'you_tab.dart';

/// The app's spine: three tabs, no drawer, no hamburger.
///
/// Each tab answers exactly one question:
///   Alarms — "what will wake me, and when?"
///   Sleep  — "how did I sleep?"
///   You    — "how am I doing over time?"
///
/// Chrome follows the HIG: a translucent navigation bar with a settings
/// action, and a translucent tab bar over a near-black canvas. Everything
/// else is reached from a screen, never from the tab bar.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.isar});

  final Isar isar;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _titles = ['Alarms', 'Sleep', 'You'];

  /// Tabs are built on first visit and kept alive afterwards (#136), so a
  /// cold start only runs the visible tab's initState and Isar queries.
  late final List<Widget?> _tabs;
  late final List<bool> _built;

  @override
  void initState() {
    super.initState();
    _tabs = List<Widget?>.filled(3, null);
    _built = List<bool>.filled(3, false);
    _built[0] = true;
  }

  void _select(int index) {
    setState(() {
      _index = index;
      _built[index] = true;
    });
  }

  Widget _tabAt(int index) {
    if (!_built[index]) return const SizedBox.shrink();
    return _tabs[index] ??= switch (index) {
      0 => AlarmsTab(isar: widget.isar),
      1 => SleepTab(isar: widget.isar),
      _ => YouTab(isar: widget.isar),
    };
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: AppColors.background,
      navigationBar: RiseNavBar(
        title: _titles[_index],
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_index == 0)
              RiseNavAction(
                icon: CupertinoIcons.add,
                tooltip: 'New alarm',
                onPressed: () => Navigator.of(context).pushNamed('/alarm-new'),
              ),
            RiseNavAction(
              icon: CupertinoIcons.gear_alt,
              tooltip: 'Settings',
              onPressed: () => Navigator.of(context).pushNamed('/settings'),
            ),
          ],
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: IndexedStack(
              index: _index,
              children: [for (var i = 0; i < 3; i++) _tabAt(i)],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: CupertinoTabBar(
              currentIndex: _index,
              onTap: _select,
              backgroundColor: AppColors.background.withValues(alpha: 0.9),
              activeColor: AppColors.primary,
              inactiveColor: AppColors.onSurfaceVariant,
              border: const Border(
                top: BorderSide(
                  color: AppColors.outline,
                  width: AppColors.hairline,
                ),
              ),
              items: const [
                BottomNavigationBarItem(
                  icon: Icon(CupertinoIcons.alarm),
                  activeIcon: Icon(CupertinoIcons.alarm_fill),
                  label: 'Alarms',
                ),
                BottomNavigationBarItem(
                  icon: Icon(CupertinoIcons.moon),
                  activeIcon: Icon(CupertinoIcons.moon_fill),
                  label: 'Sleep',
                ),
                BottomNavigationBarItem(
                  icon: Icon(CupertinoIcons.person_crop_circle),
                  activeIcon: Icon(CupertinoIcons.person_crop_circle_fill),
                  label: 'You',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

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

  @override
  Widget build(BuildContext context) {
    final tabs = [
      AlarmsTab(isar: widget.isar),
      SleepTab(isar: widget.isar),
      YouTab(isar: widget.isar),
    ];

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
            child: IndexedStack(index: _index, children: tabs),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: CupertinoTabBar(
              currentIndex: _index,
              onTap: (index) => setState(() => _index = index),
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

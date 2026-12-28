import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';

/// White bottom bar. The active tab is filled and coloured, with a short line
/// above it.
class BottomNav extends StatelessWidget {
  final int currentIndex;
  final bool showChat;
  final String role;
  final ValueChanged<int> onTap;

  const BottomNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.showChat = true,
    this.role = 'customer',
  });

  List<_NavTab> get _tabs => role == 'staff'
      ? const [
          _NavTab(Icons.dashboard_outlined, Icons.dashboard_rounded, 'Dashboard'),
          _NavTab(Icons.calendar_month_outlined, Icons.calendar_month_rounded,
              'Rota'),
          _NavTab(Icons.work_outline, Icons.work_rounded, 'My Jobs'),
          _NavTab(Icons.chat_bubble_outline, Icons.chat_bubble_rounded,
              'Messages'),
          _NavTab(Icons.person_outline, Icons.person_rounded, 'Profile'),
        ]
      : [
          const _NavTab(Icons.home_outlined, Icons.home_rounded, 'Home'),
          const _NavTab(
              Icons.grid_view_outlined, Icons.grid_view_rounded, 'Categories'),
          const _NavTab(
              Icons.assignment_outlined, Icons.assignment_rounded, 'Bookings'),
          if (showChat)
            const _NavTab(Icons.chat_bubble_outline_rounded,
                Icons.chat_bubble_rounded, 'Chat'),
          const _NavTab(
              Icons.person_outline_rounded, Icons.person_rounded, 'Account'),
        ];

  @override
  Widget build(BuildContext context) {
    final tabs = _tabs;
    final accent = role == 'staff' ? AppTheme.goldDark : AppTheme.blue;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.white,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: .07),
              blurRadius: 16,
              offset: const Offset(0, -4)),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          top: false,
          child: Row(children: [
            for (var i = 0; i < tabs.length; i++)
              Expanded(child: _item(tabs[i], i, accent)),
          ]),
        ),
      ),
    );
  }

  Widget _item(_NavTab tab, int i, Color accent) {
    final active = i == currentIndex;
    final color = active ? accent : AppTheme.textMid;
    return Semantics(
      selected: active,
      button: true,
      child: InkResponse(
        onTap: () => onTap(i),
        radius: 40,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            width: active ? 28 : 0,
            height: 3,
            decoration: BoxDecoration(
                color: accent,
                borderRadius:
                    const BorderRadius.vertical(bottom: Radius.circular(3))),
          ),
          const SizedBox(height: 9),
          Icon(active ? tab.active : tab.icon, size: 24, color: color),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(tab.label,
                  maxLines: 1,
                  style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: color)),
            ),
          ),
          const SizedBox(height: 9),
        ]),
      ),
    );
  }
}

class _NavTab {
  final IconData icon;
  final IconData active;
  final String label;
  const _NavTab(this.icon, this.active, this.label);
}

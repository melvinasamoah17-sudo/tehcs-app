import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../services/app_lock.dart';
import '../services/customer_notices.dart';
import '../theme/app_theme.dart';

/// Bell on the customer home page. Tapping it drops down the notifications;
/// new ones also drop down by themselves for a few seconds.
class CustomerNotificationBell extends StatefulWidget {
  final CustomerNotices? notices;
  const CustomerNotificationBell({super.key, required this.notices});

  @override
  State<CustomerNotificationBell> createState() =>
      _CustomerNotificationBellState();
}

class _CustomerNotificationBellState extends State<CustomerNotificationBell> {
  static const _bannerTime = Duration(seconds: 5);
  OverlayEntry? _banner;
  Timer? _timer;
  bool _panelOpen = false;

  @override
  void initState() {
    super.initState();
    widget.notices?.addListener(_schedule);
    AppLock.locked.addListener(_schedule);
    _schedule();
  }

  @override
  void dispose() {
    widget.notices?.removeListener(_schedule);
    AppLock.locked.removeListener(_schedule);
    _timer?.cancel();
    _banner?.remove();
    super.dispose();
  }

  /// Waits a moment so the page is visible before anything drops down.
  void _schedule() {
    if (_banner != null || (_timer?.isActive ?? false)) return;
    _timer = Timer(const Duration(milliseconds: 900), _showNext);
  }

  void _showNext() {
    // Not behind the lock screen, where nobody would see it.
    if (!mounted || _panelOpen || _banner != null || AppLock.locked.value) {
      return;
    }
    final notice = widget.notices?.takeNextBanner();
    if (notice == null) return;
    _banner = OverlayEntry(
      builder: (_) => _Banner(
        notice: notice,
        onTap: () {
          _closeBanner();
          _open();
        },
        onClose: _closeBanner,
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(_banner!);
    _timer = Timer(_bannerTime, _closeBanner);
  }

  void _closeBanner() {
    _timer?.cancel();
    _banner?.remove();
    _banner = null;
    if (mounted) _schedule();
  }

  Future<void> _open() async {
    final notices = widget.notices;
    if (notices == null || _panelOpen) return;
    _panelOpen = true;
    _timer?.cancel();
    _banner?.remove();
    _banner = null;
    if (notices.failed) notices.listen();
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close notifications',
      barrierColor: Colors.black38,
      transitionDuration: const Duration(milliseconds: 220),
      transitionBuilder: (_, animation, __, child) => SlideTransition(
        position: Tween(begin: const Offset(0, -1), end: Offset.zero).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
        child: child,
      ),
      pageBuilder: (_, __, ___) => _Panel(notices: notices),
    );
    _panelOpen = false;
    notices.markAllRead();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.notices ?? const AlwaysStoppedAnimation(0),
        builder: (_, __) {
          final unread = widget.notices?.unread ?? 0;
          return IconButton(
            tooltip: unread == 0
                ? 'Notifications'
                : '$unread new notification${unread == 1 ? '' : 's'}',
            onPressed: _open,
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text(unread > 9 ? '9+' : '$unread'),
              backgroundColor: AppTheme.red,
              child: const Icon(Icons.notifications_rounded,
                  size: 26, color: AppTheme.navyDark),
            ),
          );
        },
      );
}

class _NoticeIcon extends StatelessWidget {
  final CustomerNotice notice;
  const _NoticeIcon(this.notice);

  @override
  Widget build(BuildContext context) {
    final color = notice.isWelcome ? AppTheme.goldDark : AppTheme.blue;
    return CircleAvatar(
      radius: 20,
      backgroundColor: color.withValues(alpha: .12),
      child: Icon(
          notice.isWelcome ? Icons.waving_hand_rounded : Icons.campaign_rounded,
          color: color,
          size: 21),
    );
  }
}

class _Banner extends StatelessWidget {
  final CustomerNotice notice;
  final VoidCallback onTap, onClose;
  const _Banner(
      {required this.notice, required this.onTap, required this.onClose});

  @override
  Widget build(BuildContext context) => Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: SafeArea(
          child: TweenAnimationBuilder(
            tween: Tween(begin: -1.0, end: 0.0),
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            builder: (_, y, child) => FractionalTranslation(
                translation: Offset(0, y * 1.5), child: child),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Semantics(
                liveRegion: true,
                child: Material(
                  color: AppTheme.white,
                  elevation: 8,
                  shadowColor: Colors.black38,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onTap,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
                      child: Row(children: [
                        _NoticeIcon(notice),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(notice.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.poppins(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.navyDark)),
                                Text(notice.body,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.inter(
                                        fontSize: 13.5,
                                        color: AppTheme.textMid)),
                              ]),
                        ),
                        IconButton(
                            tooltip: 'Close',
                            onPressed: onClose,
                            icon: const Icon(Icons.close_rounded, size: 20)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

class _Panel extends StatelessWidget {
  final CustomerNotices notices;
  const _Panel({required this.notices});

  static String _when(DateTime at) {
    final now = DateTime.now(), ago = now.difference(at);
    if (ago.inMinutes < 1) return 'Just now';
    if (ago.inMinutes < 60) return '${ago.inMinutes} min ago';
    final time = DateFormat('HH:mm').format(at);
    if (DateUtils.isSameDay(now, at)) return 'Today, $time';
    return '${DateFormat('d MMM yyyy').format(at)}, $time';
  }

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .75,
              maxWidth: 600),
          child: Material(
            color: AppTheme.white,
            borderRadius:
                const BorderRadius.vertical(bottom: Radius.circular(24)),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              bottom: false,
              child: ListenableBuilder(
                listenable: notices,
                builder: (_, __) {
                  final all = notices.all;
                  return Column(mainAxisSize: MainAxisSize.min, children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
                      child: Row(children: [
                        Expanded(
                          child: Text('Notifications',
                              style: GoogleFonts.poppins(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.navyDark)),
                        ),
                        IconButton(
                            tooltip: 'Close',
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close_rounded)),
                      ]),
                    ),
                    if (notices.failed)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                        child: Text(
                            'Announcements could not be loaded. Please try again later.',
                            style: GoogleFonts.inter(
                                fontSize: 13, color: AppTheme.red)),
                      ),
                    Flexible(
                      child: all.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(32),
                              child: Text('No notifications yet.',
                                  style: GoogleFonts.inter(
                                      fontSize: 15, color: AppTheme.textMid)),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              padding: const EdgeInsets.only(bottom: 16),
                              itemCount: all.length,
                              separatorBuilder: (_, __) => const Divider(
                                  height: 1, indent: 72, endIndent: 20),
                              itemBuilder: (_, i) => _row(all[i]),
                            ),
                    ),
                  ]);
                },
              ),
            ),
          ),
        ),
      );

  Widget _row(CustomerNotice n) {
    final unread = notices.isUnread(n);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _NoticeIcon(n),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(n.title,
                style: GoogleFonts.poppins(
                    fontSize: 14.5,
                    fontWeight: unread ? FontWeight.w700 : FontWeight.w600,
                    color: AppTheme.navyDark)),
            const SizedBox(height: 2),
            Text(n.body,
                style: GoogleFonts.inter(
                    fontSize: 14, height: 1.4, color: AppTheme.textMid)),
            const SizedBox(height: 4),
            Text(_when(n.at),
                style:
                    GoogleFonts.inter(fontSize: 12, color: AppTheme.textMid)),
          ]),
        ),
        if (unread)
          Semantics(
            label: 'New',
            child: Container(
              width: 9,
              height: 9,
              margin: const EdgeInsets.only(left: 8, top: 7),
              decoration: const BoxDecoration(
                  color: AppTheme.red, shape: BoxShape.circle),
            ),
          ),
      ]),
    );
  }
}

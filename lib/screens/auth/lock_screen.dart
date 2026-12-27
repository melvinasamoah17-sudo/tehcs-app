import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import '../../services/app_lock.dart';
import '../../services/call_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/face_scan.dart';

/// Covers the whole app with [LockScreen] while it is locked. The screens
/// underneath stay as they were. It steps aside during calls, so a call can
/// still be answered, and returns when the call ends.
class AppLockGate extends StatefulWidget {
  final Widget child;
  final Future<void> Function() onSignOut;
  const AppLockGate({super.key, required this.child, required this.onSignOut});

  static bool get covering =>
      AppLock.locked.value && !CallService.inCallChanges.value;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> {
  final _changes =
      Listenable.merge([AppLock.locked, CallService.inCallChanges]);

  @override
  void initState() {
    super.initState();
    _changes.addListener(_update);
  }

  @override
  void dispose() {
    _changes.removeListener(_update);
    super.dispose();
  }

  void _update() {
    if (!mounted) return;
    if (AppLockGate.covering) FocusManager.instance.primaryFocus?.unfocus();
    // Call screens report changes while they are being built.
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
      setState(() {});
    } else {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final covering = AppLockGate.covering;
    return Stack(children: [
      Positioned.fill(
        child: ExcludeSemantics(
          excluding: covering,
          child: ExcludeFocus(excluding: covering, child: widget.child),
        ),
      ),
      if (covering)
        Positioned.fill(child: LockScreen(onSignOut: widget.onSignOut)),
    ]);
  }
}

class LockScreen extends StatefulWidget {
  final Future<void> Function() onSignOut;
  final Future<bool> Function() authenticate;
  const LockScreen({
    super.key,
    required this.onSignOut,
    this.authenticate = AppLock.authenticate,
  });

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  FaceScanPhase _phase = FaceScanPhase.idle;
  String? _error;
  bool _checking = false;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scan());
  }

  @override
  void dispose() {
    if (_checking) AppLock.cancel();
    super.dispose();
  }

  Future<void> _scan() async {
    if (!mounted || _checking || _leaving) return;
    _checking = true;
    setState(() {
      _phase = FaceScanPhase.scanning;
      _error = null;
    });
    var ok = false;
    String? error;
    try {
      ok = await widget.authenticate();
      if (!ok) error = 'Not recognised or cancelled. Please try again.';
    } on PlatformException catch (e) {
      debugPrint('App unlock failed: ${e.code} ${e.message}');
      error = AppLock.describe(e);
    } catch (e) {
      debugPrint('App unlock failed: $e');
      error = 'Could not check your identity. Please try again.';
    }
    _checking = false;
    if (!mounted || _leaving) return;
    if (!ok) {
      setState(() {
        _phase = FaceScanPhase.failed;
        _error = error;
      });
      return;
    }
    setState(() => _phase = FaceScanPhase.processing);
    await Future.delayed(const Duration(milliseconds: 600));
    if (!mounted || _leaving) return;
    setState(() => _phase = FaceScanPhase.success);
    HapticFeedback.lightImpact();
    await Future.delayed(const Duration(milliseconds: 600));
    if (mounted && !_leaving) AppLock.unlock();
  }

  Future<void> _signOut() async {
    setState(() => _leaving = true);
    try {
      await widget.onSignOut();
    } catch (e) {
      debugPrint('Sign-out from lock screen failed: $e');
      if (mounted) {
        setState(() {
          _leaving = false;
          _error = 'Could not sign out. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final canRetry =
        _phase == FaceScanPhase.failed || _phase == FaceScanPhase.idle;
    final passed = _phase == FaceScanPhase.processing ||
        _phase == FaceScanPhase.success;
    final status = switch (_phase) {
      FaceScanPhase.scanning => 'Scanning',
      FaceScanPhase.processing => 'Processing',
      FaceScanPhase.success => 'Unlocked',
      _ => 'TEHCS is locked',
    };
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Material(
        color: AppTheme.navyDark,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (_, box) => SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    minHeight: box.maxHeight - 48, minWidth: double.infinity),
                child: Column(children: [
                  const SizedBox(height: 48),
                  FaceScan(phase: _phase),
                  const SizedBox(height: 32),
                  Semantics(
                    liveRegion: true,
                    child: Text(status,
                        textAlign: TextAlign.center,
                        style: text.headlineMedium
                            ?.copyWith(color: AppTheme.white)),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _error ??
                        'Use your face, fingerprint or phone PIN to continue.',
                    textAlign: TextAlign.center,
                    style: text.bodyMedium?.copyWith(
                        color: _error == null ? Colors.white70 : FaceScan.red),
                  ),
                  const SizedBox(height: 32),
                  // Keeps its space so nothing jumps when it appears.
                  Visibility.maintain(
                    visible: canRetry,
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: canRetry && !_leaving ? _scan : null,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.gold,
                          foregroundColor: AppTheme.navyDark,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text('Try again'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: passed || _leaving ? null : _signOut,
                    style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        disabledForegroundColor: Colors.white30),
                    child: const Text('Sign in with password instead'),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../platform/web_env.dart';
import '../state/session.dart';
import '../theme/colors.dart';

/// Web only (book.swoopdry.in): a slim bar under the app that
///  1. tells iPhone users to "Add to Home Screen" (full screen app, and the
///     only way iPhone allows notifications), and
///  2. once signed in, offers to turn on order notifications (OneSignal).
/// It also links the browser's push subscription to the signed-in user.
/// On Android it returns [child] untouched.
class WebAppBanner extends StatefulWidget {
  const WebAppBanner({super.key, required this.child});
  final Widget child;

  @override
  State<WebAppBanner> createState() => _WebAppBannerState();
}

enum _Hint { none, install, push }

class _WebAppBannerState extends State<WebAppBanner> {
  static const _installKey = 'web_hint_install_dismissed';
  static const _pushKey = 'web_hint_push_dismissed';

  bool _installDismissed = true;
  bool _pushDismissed = true;
  bool _busy = false;
  String? _pushUserId; // user the push subscription is linked to

  bool get _pushOn => AppConfig.oneSignalAppId.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) return;
    if (_pushOn) WebEnv.initPush(AppConfig.oneSignalAppId);
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      setState(() {
        _installDismissed = p.getBool(_installKey) ?? false;
        _pushDismissed = p.getBool(_pushKey) ?? false;
      });
    });
  }

  void _syncPushUser(Session s) {
    if (!_pushOn) return;
    final id = s.user?.id;
    if (id == _pushUserId) return;
    _pushUserId = id;
    if (id != null) {
      WebEnv.loginPush(id, s.user?.role?.name);
    } else {
      WebEnv.logoutPush();
    }
  }

  _Hint _hint(Session s) {
    if (s.stage == AppStage.loading) return _Hint.none; // not over the splash
    if (WebEnv.isIos && !WebEnv.isStandalone && !_installDismissed) {
      return _Hint.install;
    }
    if (_pushOn &&
        !_pushDismissed &&
        s.user != null &&
        WebEnv.pushSupported &&
        WebEnv.pushPermission == 'default') {
      return _Hint.push;
    }
    return _Hint.none;
  }

  Future<void> _dismiss(_Hint h) async {
    setState(() {
      if (h == _Hint.install) _installDismissed = true;
      if (h == _Hint.push) _pushDismissed = true;
    });
    final p = await SharedPreferences.getInstance();
    await p.setBool(h == _Hint.install ? _installKey : _pushKey, true);
  }

  Future<void> _turnOnPush() async {
    setState(() => _busy = true);
    await WebEnv.optInPush();
    if (!mounted) return;
    setState(() => _busy = false); // permission is no longer 'default': bar hides
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return widget.child;
    final session = context.watch<Session>();
    _syncPushUser(session);
    final hint = _hint(session);
    if (hint == _Hint.none) return widget.child;

    return Column(
      children: [
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeBottom: true,
            child: widget.child,
          ),
        ),
        Material(
          color: SdColors.night,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
              child: Row(
                children: [
                  Icon(
                    hint == _Hint.install ? Icons.ios_share : Icons.notifications_active_outlined,
                    color: SdColors.lime,
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      hint == _Hint.install
                          ? 'Install Swoopdry: tap Share, then "Add to Home Screen". '
                              'You get order notifications only from the installed app.'
                          : 'Get a notification when your rider is on the way and your clothes are ready.',
                      style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.35),
                    ),
                  ),
                  if (hint == _Hint.push)
                    TextButton(
                      onPressed: _busy ? null : _turnOnPush,
                      style: TextButton.styleFrom(foregroundColor: SdColors.lime),
                      child: Text(_busy ? '...' : 'Turn on',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => _dismiss(hint),
                    icon: const Icon(Icons.close, color: Colors.white70, size: 20),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lantern/core/common/common.dart';
import 'package:lantern/core/models/lantern_status.dart';
import 'package:lantern/core/models/macos_extension_state.dart';
import 'package:lantern/features/macos_extension/provider/macos_extension_notifier.dart';
import 'package:lantern/features/vpn/provider/vpn_notifier.dart';
import 'package:lantern/features/vpn/provider/vpn_status_notifier.dart';
import 'package:lantern/features/vpn/vpn_switch.dart';

class _FakeVpnNotifier extends VpnNotifier {
  int toggles = 0;

  @override
  VPNStatus build() => VPNStatus.disconnected;

  @override
  Future<Either<Failure, String>> onVPNStateChange() async {
    toggles++;
    return right('ok');
  }

  void setStatus(VPNStatus status) => state = status;
}

class _FakeVpnStatus extends VPNStatusNotifier {
  @override
  Stream<LanternStatus> build() => const Stream.empty();
}

void main() {
  tearDown(() => PlatformUtils.isTv = false);

  Future<_FakeVpnNotifier> pumpSwitch(WidgetTester tester) async {
    final vpn = _FakeVpnNotifier();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vpnProvider.overrideWith(() => vpn),
          vPNStatusProvider.overrideWith(_FakeVpnStatus.new),
          macosExtensionProvider.overrideWithValue(
            const MacOSExtensionState(SystemExtensionStatus.activated),
          ),
        ],
        child: ScreenUtilInit(
          designSize: mobileSize,
          child: MaterialApp(
            home: Scaffold(body: Center(child: VPNSwitch())),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return vpn;
  }

  testWidgets('D-pad select toggles the VPN on TV', (tester) async {
    PlatformUtils.isTv = true;
    final vpn = await pumpSwitch(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(vpn.toggles, 1);
  });

  testWidgets('Enter and NumpadEnter toggle the VPN on TV', (tester) async {
    PlatformUtils.isTv = true;
    final vpn = await pumpSwitch(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
    await tester.pumpAndSettle();
    expect(vpn.toggles, 2);
  });

  testWidgets(
    'focus stays anchored on VPNSwitch across VPN state transitions on TV',
    (tester) async {
      PlatformUtils.isTv = true;
      final vpn = await pumpSwitch(tester);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'VPNSwitch');

      for (final next in [
        VPNStatus.connecting,
        VPNStatus.connected,
        VPNStatus.disconnecting,
        VPNStatus.disconnected,
      ]) {
        vpn.setStatus(next);
        // Use pump() rather than pumpAndSettle(): CircularProgressIndicator
        // animates continuously during connecting/disconnecting.
        await tester.pump();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'VPNSwitch',
          reason: 'focus must remain anchored in $next',
        );
      }

      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(vpn.toggles, 1);
    },
  );

  testWidgets('a route pushed over the switch takes focus away from it', (
    tester,
  ) async {
    PlatformUtils.isTv = true;
    final vpn = await pumpSwitch(tester);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('onboarding')),
      ),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(
      vpn.toggles,
      0,
      reason: 'covered switch must not react to the remote',
    );

    navigator.pop();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(vpn.toggles, 1, reason: 'focus returns to the switch on TV');
  });

  testWidgets('keyboard focus returns to the switch after a dialog off TV', (
    tester,
  ) async {
    final vpn = await pumpSwitch(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      DialogRoute<void>(
        context: navigator.context,
        builder: (_) => const Text('dialog'),
      ),
    );
    await tester.pumpAndSettle();
    navigator.pop();
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(vpn.toggles, 1);
  });
}

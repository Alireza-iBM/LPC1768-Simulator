import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_embeddedsystems/app/app.dart';
import 'package:flutter_application_embeddedsystems/app/team_members.dart';

void main() {
  testWidgets('compact navigation, appearance, and full-height hardware', (
    t,
  ) async {
    t.view.physicalSize = const Size(435, 580);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const LPC1768SimulatorApp());
    await t.pumpAndSettle();

    Future<void> go(String page) async {
      await t.tap(find.byTooltip('Open navigation menu'));
      await t.pumpAndSettle();
      final item = find.descendant(
        of: find.byType(Drawer),
        matching: find.text(page),
      );
      await t.ensureVisible(item);
      await t.tap(item);
      await t.pumpAndSettle();
    }

    await go('Settings');
    Future<void> palette(String name) async {
      await t.tap(find.byKey(const ValueKey('palette-picker')));
      await t.pumpAndSettle();
      final option = find.text(name).last;
      await t.ensureVisible(option);
      await t.tap(option);
      await t.pumpAndSettle();
    }

    await palette('Pure White');
    final slider = find.byType(Slider);
    expect(Theme.of(t.element(slider)).scaffoldBackgroundColor, Colors.white);
    await palette('Pure Black');
    expect(Theme.of(t.element(slider)).scaffoldBackgroundColor, Colors.black);
    await t.ensureVisible(slider);
    final rect = t.getRect(slider);
    await t.tapAt(Offset(rect.right - 20, rect.center.dy));
    await t.pumpAndSettle();
    expect(
      MediaQuery.textScalerOf(t.element(slider)).scale(10),
      greaterThan(10),
    );

    await go('Hardware');
    final board = find.byKey(const ValueKey('board-frame'));
    expect(t.getSize(board).height, greaterThan(200));
    expect(find.byTooltip('Zoom in'), findsOneWidget);
    await go('CPU & Memory');
    expect(find.text('CPU'), findsOneWidget);
    expect(find.text('Memory'), findsOneWidget);
    await go('About');
    expect(find.text('Hasti Shamsini'), findsOneWidget);
    final teamEmails = teamMembers.where((member) => member.email.isNotEmpty);
    for (final member in teamEmails) {
      final card = find.ancestor(
        of: find.text(member.name),
        matching: find.byType(Card),
      );
      expect(
        find.descendant(
          of: card,
          matching: find.widgetWithText(TextButton, member.email),
        ),
        findsOneWidget,
      );
    }
    for (final member in teamMembers.where(
      (member) => member.github.isNotEmpty,
    )) {
      expect(find.widgetWithText(TextButton, member.github), findsOneWidget);
    }
    expect(find.textContaining('@'), findsNWidgets(teamEmails.length));

    t.view.physicalSize = const Size(1366, 768);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    final hardware = t.getTopLeft(find.text('Hardware'));
    expect(
      hardware.dy,
      greaterThan(t.getTopLeft(find.text('IDE Workspace')).dy),
    );
    expect(hardware.dy, lessThan(t.getTopLeft(find.text('Simulator').last).dy));
  });
}

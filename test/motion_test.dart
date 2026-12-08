import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:panelforge/widgets/motion.dart';

Widget _app(Widget child, {bool reduce = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Scaffold(body: child),
  ),
);

void main() {
  testWidgets('FadeSlideIn ends fully visible', (tester) async {
    await tester.pumpWidget(_app(const FadeSlideIn(index: 3, child: Text('item'))));
    await tester.pump(const Duration(seconds: 2));
    final opacity = tester.widget<Opacity>(
      find.ancestor(of: find.text('item'), matching: find.byType(Opacity)).first,
    );
    expect(opacity.opacity, 1);
  });

  testWidgets('FadeSlideIn shows instantly when animations are reduced', (tester) async {
    await tester.pumpWidget(_app(const FadeSlideIn(index: 0, child: Text('item')), reduce: true));
    expect(find.text('item'), findsOneWidget);
    expect(find.ancestor(of: find.text('item'), matching: find.byType(Opacity)), findsNothing);
  });

  testWidgets('PressableScale does not swallow taps', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      _app(PressableScale(child: TextButton(onPressed: () => taps++, child: const Text('go')))),
    );
    await tester.tap(find.text('go'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(taps, 1);
  });

  testWidgets('PopOnActivate keeps its child after toggling', (tester) async {
    Widget build(bool on) => _app(PopOnActivate(active: on, child: const Icon(Icons.favorite)));
    await tester.pumpWidget(build(false));
    await tester.pumpWidget(build(true));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byIcon(Icons.favorite), findsOneWidget);
  });

  testWidgets('skeleton loaders render without overflow', (tester) async {
    for (final w in const [HomeSkeleton(), SeriesDetailSkeleton(), ListSkeleton()]) {
      await tester.pumpWidget(_app(SingleChildScrollView(child: SizedBox(height: 1400, child: w))));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
  });
}

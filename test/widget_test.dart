import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:vidio_editor/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall methodCall) async {
        return '.';
      },
    );
  });

  testWidgets('VidioEditorApp launches and renders Home title', (WidgetTester tester) async {
    await tester.pumpWidget(const VidioEditorApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('VIDIO EDITOR'), findsOneWidget);
  });
}

// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lumos_store/main.dart';
import 'package:lumos_store/providers/auth_provider.dart';
import 'package:lumos_store/providers/cart_provider.dart';
import 'package:lumos_store/providers/wishlist_provider.dart';
import 'package:lumos_store/screens/checkout_screen.dart';

void main() {
  testWidgets('LumosStoreApp renders search bar smoke test', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    // Build our app and trigger a frame.
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthProvider()),
          ChangeNotifierProxyProvider<AuthProvider, CartProvider>(
            create: (_) => CartProvider(),
            update: (_, auth, cart) =>
                (cart ?? CartProvider())..syncWithAuth(auth.token),
          ),
          ChangeNotifierProxyProvider<AuthProvider, WishlistProvider>(
            create: (_) => WishlistProvider(),
            update: (_, auth, wishlist) =>
                (wishlist ?? WishlistProvider())..syncWithAuth(auth.token),
          ),
        ],
        child: const LumosStoreApp(),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Verify the search bar and shopping bag icons (AppBar + BottomNav Cart tab) are displayed.
    expect(find.byIcon(Icons.search), findsOneWidget);
    expect(find.byIcon(Icons.shopping_bag_outlined), findsNWidgets(2));

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('CheckoutScreen renders contact form and compact bottom bar', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthProvider()),
          ChangeNotifierProvider(create: (_) => CartProvider()),
          ChangeNotifierProvider(create: (_) => WishlistProvider()),
        ],
        child: const MaterialApp(home: CheckoutScreen()),
      ),
    );
    await tester.pump();

    expect(find.text('1. CONTACT INFORMATION'), findsOneWidget);
    expect(find.text('Full Name *'), findsOneWidget);
    expect(find.text('Phone Number *'), findsOneWidget);
    expect(find.text('Email Address *'), findsOneWidget);
    expect(find.text('CONTINUE →'), findsOneWidget);

    final buttonSize = tester.getSize(
      find.widgetWithText(ElevatedButton, 'CONTINUE →'),
    );
    expect(buttonSize.height, equals(50.0));
  });
}

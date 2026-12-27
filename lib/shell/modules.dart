import 'package:flutter/material.dart';

import '../core/app.dart';
import '../modules/clients/clients_screen.dart';
import '../modules/home/more_screen.dart';
import '../modules/home/today_screen.dart';
import '../modules/jobs/jobs_screen.dart';
import '../modules/pricelist/pricelist_screen.dart';
import '../modules/protocols/protocols_screen.dart';
import '../modules/protocols/reminders.dart';
import '../modules/quotes/quotes_screen.dart';
import '../modules/settings/settings_screen.dart';
import '../modules/shopping/shopping_screen.dart';
import '../modules/stock/restock.dart';
import '../modules/stock/stock_screen.dart';
import '../modules/users/users_screen.dart';

/// Wszystko, co menu musi wiedzieć o module.
class AppModule {
  const AppModule(
    this.label,
    this.icon,
    this.screen, {
    this.phoneTab = false,
    this.visible,
    this.badge,
  });
  final String label;
  final IconData icon;
  final Widget Function(AppData) screen;

  /// Na telefonie: na dolnym pasku, a nie w „Więcej”.
  final bool phoneTab;
  final bool Function(AppData)? visible;

  /// Liczba spraw na znaczku.
  final int Function(AppData)? badge;

  bool shown(AppData app) => visible?.call(app) ?? true;
  int count(AppData app) => badge?.call(app) ?? 0;
}

int _missing(AppData app) => shortages(app).length;

/// Nowy moduł to jeden wpis: menu na komputerze, dolny pasek i „Więcej”
/// biorą wszystko stąd.
const modules = <AppModule>[
  AppModule('Dziś', Icons.today_outlined, TodayScreen.new, phoneTab: true),
  AppModule('Zlecenia', Icons.event_outlined, JobsScreen.new),
  AppModule(
    'Wyceny',
    Icons.request_quote_outlined,
    QuotesScreen.new,
    phoneTab: true,
  ),
  AppModule('Klienci', Icons.people_outline, ClientsScreen.new, phoneTab: true),
  AppModule(
    'Protokoły',
    Icons.fact_check_outlined,
    ProtocolsScreen.new,
    badge: dueCount,
  ),
  AppModule('Cennik', Icons.list_alt, PriceListScreen.new),
  AppModule(
    'Zakupy',
    Icons.shopping_cart_outlined,
    ShoppingScreen.new,
    phoneTab: true,
    badge: _missing,
  ),
  AppModule('Magazyn', Icons.warehouse_outlined, StockScreen.new),
  AppModule(
    'Pracownicy',
    Icons.badge_outlined,
    UsersScreen.new,
    visible: managesUsers,
  ),
  AppModule('Ustawienia', Icons.settings_outlined, SettingsScreen.new),
];

/// Zakładki dolnego paska na telefonie. „Więcej” zbiera resztę i ich znaczki.
List<AppModule> phoneTabs() => [
  ...modules.where((m) => m.phoneTab),
  const AppModule('Więcej', Icons.menu, MoreScreen.new, badge: _moreBadge),
];

int _moreBadge(AppData app) => modules
    .where((m) => !m.phoneTab && m.shown(app))
    .fold(0, (sum, m) => sum + m.count(app));

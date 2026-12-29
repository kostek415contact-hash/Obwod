import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/modules/clients/ui/clients_screen.dart';
import 'package:obwod/modules/home/ui/more_screen.dart';
import 'package:obwod/modules/home/ui/today_screen.dart';
import 'package:obwod/modules/jobs/ui/jobs_screen.dart';
import 'package:obwod/modules/pricelist/ui/pricelist_screen.dart';
import 'package:obwod/modules/protocols/ui/protocols_screen.dart';
import 'package:obwod/modules/protocols/data/reminders.dart';
import 'package:obwod/modules/quotes/ui/quotes_screen.dart';
import 'package:obwod/modules/settings/ui/settings_screen.dart';
import 'package:obwod/modules/shopping/ui/shopping_screen.dart';
import 'package:obwod/modules/stock/data/restock.dart';
import 'package:obwod/modules/stock/ui/stock_screen.dart';
import 'package:obwod/modules/users/ui/users_screen.dart';

/// Wszystko, co menu musi wiedzieć o module.
class AppModule {
  const AppModule(
    this.label,
    this.icon,
    this.screen, {
    this.phoneTab = false,
    this.visible,
    this.badge,
    this.area,
  });
  final String label;
  final IconData icon;
  final Widget Function(AppData) screen;

  /// Na telefonie: na dolnym pasku, a nie w „Więcej”.
  final bool phoneTab;
  final bool Function(AppData)? visible;

  /// Liczba spraw na znaczku.
  final int Function(AppData)? badge;

  /// Dział uprawnień; bez podglądu modułu nie ma w menu.
  final String? area;

  bool shown(AppData app) =>
      (visible?.call(app) ?? true) && (area == null || app.access.sees(area!));
  int count(AppData app) => badge?.call(app) ?? 0;
}

int _missing(AppData app) => shortages(app).length;

/// Nowy moduł to jeden wpis: menu na komputerze, dolny pasek i „Więcej”
/// biorą wszystko stąd.
const modules = <AppModule>[
  AppModule('Dziś', Icons.today_outlined, TodayScreen.new, phoneTab: true),
  AppModule('Zlecenia', Icons.event_outlined, JobsScreen.new, area: 'job'),
  AppModule(
    'Wyceny',
    Icons.request_quote_outlined,
    QuotesScreen.new,
    area: 'quote',
    phoneTab: true,
  ),
  AppModule(
    'Klienci',
    Icons.people_outline,
    ClientsScreen.new,
    area: 'client',
    phoneTab: true,
  ),
  AppModule(
    'Protokoły',
    Icons.fact_check_outlined,
    ProtocolsScreen.new,
    area: 'protocol',
    badge: _dueBadge,
  ),
  AppModule('Cennik', Icons.list_alt, PriceListScreen.new, area: 'item'),
  AppModule(
    'Zakupy',
    Icons.shopping_cart_outlined,
    ShoppingScreen.new,
    area: 'shopping',
    phoneTab: true,
    badge: _missing,
  ),
  AppModule(
    'Magazyn',
    Icons.warehouse_outlined,
    StockScreen.new,
    area: 'stock',
  ),
  AppModule(
    'Pracownicy',
    Icons.badge_outlined,
    UsersScreen.new,
    visible: managesUsers,
  ),
  AppModule('Ustawienia', Icons.settings_outlined, SettingsScreen.new),
];

/// Zakładki dolnego paska na telefonie. „Więcej” zbiera resztę i ich znaczki.
List<AppModule> phoneTabs(AppData app) => [
  ...modules.where((m) => m.phoneTab && m.shown(app)),
  const AppModule('Więcej', Icons.menu, MoreScreen.new, badge: _moreBadge),
];

int _moreBadge(AppData app) => modules
    .where((m) => !m.phoneTab && m.shown(app))
    .fold(0, (sum, m) => sum + m.count(app));

int _dueBadge(AppData app) => dueCount(app.db, app.protocols);

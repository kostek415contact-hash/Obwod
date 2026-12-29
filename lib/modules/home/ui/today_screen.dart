import 'package:flutter/material.dart';
import 'package:obwod/modules/protocols/ui/new_protocol.dart';

import 'package:obwod/core/ui/motion.dart';
import 'package:obwod/core/util/dates.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/ui/theme.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/modules/account/ui/account.dart';
import 'package:obwod/modules/clients/ui/client_picker.dart';
import 'package:obwod/modules/clients/ui/contact.dart';
import 'package:obwod/modules/jobs/ui/job_list.dart';
import 'package:obwod/modules/jobs/data/jobs.dart';
import 'package:obwod/modules/jobs/ui/jobs_screen.dart';
import 'package:obwod/modules/payments/ui/payments_section.dart';
import 'package:obwod/modules/photos/ui/photos_screen.dart';
import 'package:obwod/modules/protocols/ui/protocol_editor.dart';
import 'package:obwod/modules/protocols/ui/protocols_screen.dart';
import 'package:obwod/modules/protocols/data/reminders.dart';
import 'package:obwod/modules/purchases/ui/purchase_screen.dart';
import 'package:obwod/modules/quotes/ui/quote_editor.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';
import 'package:obwod/modules/shopping/ui/shopping_screen.dart';
import 'package:obwod/modules/stock/data/restock.dart';

const _days = [
  'poniedziałek',
  'wtorek',
  'środa',
  'czwartek',
  'piątek',
  'sobota',
  'niedziela',
];
const _months = [
  'stycznia',
  'lutego',
  'marca',
  'kwietnia',
  'maja',
  'czerwca',
  'lipca',
  'sierpnia',
  'września',
  'października',
  'listopada',
  'grudnia',
];

/// Wyceny podpisane albo z wpłatą, za które nie zapłacono w całości.
List<(Quote, int)> unpaidQuotes(AppData app) => [
  for (final q in app.quotes.all())
    if (q.signed != null || app.payments.paid(q.id) > 0)
      if (q.gross > app.payments.paid(q.id))
        (q, q.gross - app.payments.paid(q.id)),
];

/// Ekran startowy: co teraz, szybkie działania i sprawy do załatwienia.
class TodayScreen extends StatefulWidget {
  const TodayScreen(this.app, {super.key});
  final AppData app;
  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  AppData get app => widget.app;

  void refresh() {
    if (mounted) setState(() {});
  }

  Future<void> open(Widget screen) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    refresh();
  }

  Future<void> photo() async {
    final choice = await pickClient(context, app);
    if (choice?.client case final client? when mounted) {
      await openPhotos(context, app, client);
      refresh();
    }
  }

  Widget action(String label, IconData icon, VoidCallback onTap) => Expanded(
    child: Pressable(
      child: Card(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: 82,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon),
                const SizedBox(height: 6),
                Text(label, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget todo(String title, String sub, String value, VoidCallback onTap) =>
      ListTile(
        title: Text(title),
        subtitle: Text(sub),
        trailing: Text(
          value,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        onTap: onTap,
      );

  /// Na telefonie konto i baza są tutaj, na komputerze w menu z boku.
  List<Widget> account() => [
    Row(
      children: [
        Expanded(
          child: AccountTile('Konto', accountLabel(app), () async {
            await showAccountSheet(context, app);
            refresh();
          }),
        ),
        if (app.databases case final databases?) ...[
          const SizedBox(width: 8),
          Expanded(
            child: AccountTile('Baza', databases.active.name, () async {
              await showAccountSheet(context, app);
              refresh();
            }),
          ),
        ],
      ],
    ),
    ValueListenableBuilder(
      valueListenable: app.syncStatus,
      builder: (context, status, _) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          !app.sync.loggedIn
              ? 'Dane tylko na tym urządzeniu'
              : status.isEmpty
              ? 'Zalogowano'
              : status,
          style: TextStyle(fontSize: 12, color: Palette.of(context).muted),
        ),
      ),
    ),
  ];

  List<Widget> jobs() {
    final today = dayStart(DateTime.now());
    final upcoming = visibleJobs(app)
        .where((j) => !j.done && j.day >= today)
        .take(5)
        .toList();
    return [
      const SectionLabel('Zlecenia'),
      if (upcoming.isEmpty)
        const Card(child: ListTile(title: Text('Brak zaplanowanych zleceń.'))),
      if (upcoming.isNotEmpty) _next(upcoming.first, today),
      for (final j in upcoming.skip(1))
        JobTile(app, j, showDay: true, onChanged: refresh),
      TextButton(
        onPressed: () => open(JobsScreen(app)),
        child: const Text('Kalendarz zleceń'),
      ),
    ];
  }

  Widget _next(Job j, int today) {
    final client = app.clients.byId(j.clientId);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          await openJob(context, app, j);
          refresh();
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                [
                  'Następne zlecenie',
                  if (j.day != today) formatDay(j.day),
                  if (j.time.isNotEmpty) j.time,
                ].join(' · '),
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 4),
              Text(
                j.title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (client != null) ...[
                Text(
                  [
                    client.title,
                    client.fullAddress,
                  ].where((s) => s.isNotEmpty).join(', '),
                ),
                const SizedBox(height: 8),
                ContactButtons(client),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> pending() {
    final missing = shortages(app).length;
    final due = dueCount(app.db, app.protocols);
    final unpaid = seesMoney(app) && app.access.sees('quote')
        ? unpaidQuotes(app)
        : <(Quote, int)>[];
    final drafts = !app.access.can('quote.full') || !app.access.sees('quote')
        ? <Quote>[]
        : app.quotes.all().where((q) => q.draft).toList();
    final rows = [
      if (missing > 0 && app.access.sees('shopping'))
        todo(
          'Do dokupienia',
          'braki w magazynie',
          '$missing',
          () => open(ShoppingScreen(app)),
        ),
      if (due > 0 && app.access.sees('protocol'))
        todo(
          'Przeglądy',
          'po terminie lub w ciągu 60 dni',
          '$due',
          () => open(ProtocolsScreen(app)),
        ),
      for (final (q, left) in unpaid.take(3))
        todo(
          'Do zapłaty: ${app.clients.byId(q.clientId)?.name ?? 'bez klienta'}',
          q.title.isEmpty ? formatDay(q.createdAt) : q.title,
          formatMoney(left),
          () => open(QuoteEditor(app, q)),
        ),
      for (final q in drafts.take(3))
        todo(
          'Szkic do zatwierdzenia',
          [
            app.clients.byId(q.clientId)?.name ?? 'bez klienta',
            q.title,
          ].where((s) => s.isNotEmpty).join(' · '),
          formatMoney(q.gross),
          () => open(QuoteEditor(app, q)),
        ),
    ];
    return [
      const SectionLabel('Do załatwienia'),
      Card(
        child: Column(
          children: rows.isEmpty
              ? const [ListTile(title: Text('Nic pilnego.'))]
              : rows,
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 800;
    final now = DateTime.now();
    final can = app.access;
    final buttons = [
      if (can.edits('quote'))
        action(
          '+ Wycena',
          Icons.request_quote_outlined,
          () => open(QuoteEditor(app, Quote())),
        ),
      if (can.edits('protocol'))
        action('+ Protokół', Icons.fact_check_outlined, () async {
          final p = await startProtocol(context, app);
          if (p != null && context.mounted) {
            open(ProtocolEditor(app, p));
          }
        }),
      if (can.edits('client'))
        action('Zdjęcie z pracy', Icons.photo_camera_outlined, photo),
      if (can.edits('stock') && can.edits('item'))
        action(
          'Paragon / faktura',
          Icons.receipt_long_outlined,
          () => open(PurchaseScreen(app)),
        ),
    ];
    final actions = [
      for (var i = 0; i < buttons.length; i += 2)
        Row(
          children: [
            buttons[i],
            if (i + 1 < buttons.length) ...[
              const SizedBox(width: 8),
              buttons[i + 1],
            ],
          ],
        ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Dziś'),
            Text(
              '${_days[now.weekday - 1]}, ${now.day} ${_months[now.month - 1]}',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
      body: LayoutBuilder(
        builder: (context, size) {
          if (size.maxWidth < 900) {
            return Narrow(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  if (phone) ...account(),
                  if (app.access.sees('job')) ...jobs(),
                  ...actions,
                  ...pending(),
                ],
              ),
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: app.access.sees('job') ? jobs() : const [],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [...actions, ...pending()],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

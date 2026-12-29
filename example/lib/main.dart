// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:live_pages/live_pages.dart';

void main() => runApp(const ExampleApp());

class Payment {
  const Payment(this.id, {this.settled = true});

  final int id;
  final bool settled;
}

/// Stands in for a server that returns payments by cursor, the newest first.
class Bank {
  var _payments = [for (var id = 200; id > 0; id--) Payment(id)];

  /// A new payment comes in, and the one before it is settled.
  void receive() {
    final [last, ...rest] = _payments;
    _payments = [Payment(last.id + 1, settled: false), Payment(last.id), ...rest];
  }

  Future<LivePage<Payment, int>> payments(int? before) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    final page = _payments.where((payment) => before == null || payment.id < before).take(20).toList();
    return LivePage(page, next: page.last.id > 1 ? page.last.id : null);
  }
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'live_pages',
        theme: ThemeData(colorSchemeSeed: Colors.indigo),
        darkTheme: ThemeData(colorSchemeSeed: Colors.indigo, brightness: Brightness.dark),
        home: const PaymentsPage(),
      );
}

class PaymentsPage extends StatefulWidget {
  const PaymentsPage({super.key});

  @override
  State<PaymentsPage> createState() => _PaymentsPageState();
}

class _PaymentsPageState extends State<PaymentsPage> {
  final _bank = Bank();
  late final _pages = LivePages(fetch: _bank.payments, id: (payment) => payment.id);
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      _bank.receive();
      _pages.refresh();
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: RefreshIndicator.adaptive(
          onRefresh: _pages.refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              const SliverAppBar(pinned: true, title: Text('Payments')),
              SliverLivePages(
                pages: _pages,
                itemBuilder: (context, payment) => ListTile(
                  title: Text('Payment ${payment.id}'),
                  subtitle: Text(payment.settled ? 'Settled' : 'On its way'),
                  trailing: Text('₦ ${payment.id * 1250}'),
                ),
              ),
            ],
          ),
        ),
      );
}

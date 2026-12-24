import 'package:flutter/material.dart';

import '../data/fake_data.dart';
import '../data/store.dart';
import '../theme/theme.dart';
import '../widgets/ui.dart';
import 'order_screen.dart';

/// Recent orders to act on, then common questions.
class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final orders = context.store.orders.take(4).toList();
    return Scaffold(
      body: BarPage(
        bar: const TopBar('Help'),
        builder: (_, top) => ListView(
          padding: EdgeInsets.fromLTRB(
            Sw.pad,
            top + 8,
            Sw.pad,
            MediaQuery.paddingOf(context).bottom + 32,
          ),
          children: [
            if (orders.isNotEmpty) ...[
              Text('Something wrong with an order?', style: T.heading),
              const SizedBox(height: 4),
              Text(
                'Open it to cancel, pay, or see how to reach the restaurant',
                style: T.small,
              ),
              const SizedBox(height: 10),
              SwCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final (i, o) in orders.indexed) ...[
                      if (i > 0) const Hairline(),
                      InkWell(
                        onTap: () =>
                            go(context, OrderScreen(reference: o.reference)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(o.restaurant, style: T.label),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${o.code} · ${o.shortStatus}',
                                      style: T.meta.fig,
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 20,
                                color: Sw.text3,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
            Text('Common questions', style: T.heading),
            const SizedBox(height: 4),
            Theme(
              data: Theme.of(
                context,
              ).copyWith(dividerColor: Colors.transparent),
              child: Column(
                children: [
                  for (final f in faqs)
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(bottom: 12),
                      iconColor: Sw.text2,
                      collapsedIconColor: Sw.text3,
                      title: Text(f.q, style: T.label.regular),
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(f.a, style: T.small),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

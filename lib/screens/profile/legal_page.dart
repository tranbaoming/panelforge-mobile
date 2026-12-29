import 'package:flutter/material.dart';

import '../../content/legal_content.dart';
import '../../design/pf_ui.dart';
import '../../navigation/back_navigation.dart';
import '../../services/google_play_billing_service.dart';

/// Trang văn bản: Điều khoản sử dụng, Chính sách bảo mật, Bản quyền, Câu hỏi thường gặp (`/legal/:id`).
class LegalPage extends StatelessWidget {
  final String docId;
  const LegalPage({super.key, required this.docId});

  @override
  Widget build(BuildContext context) {
    final doc = legalDocumentsFor(googlePlayBilling: GooglePlayBillingService.isSupportedPlatform)[docId];
    final isFaq = docId == 'faq';
    final c = context.pf;
    return Scaffold(
      backgroundColor: c.surfaceContainer,
      appBar: PfPushedTopBar(title: doc?.title ?? 'Không tìm thấy', onBack: () => context.popOrGo('/settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(PfSpace.screenMargin, PfSpace.lg, PfSpace.screenMargin, PfSpace.xxl),
        children: doc == null
            ? const [
                PfMessageCard(icon: Icons.description_outlined, title: 'Không tìm thấy văn bản.', tone: PfTone.info),
              ]
            : [
                Text('Cập nhật: ${doc.updated}', style: PfText.labelMd.copyWith(color: c.onSurfaceMeta)),
                if (doc.intro != null) ...[
                  const SizedBox(height: PfSpace.sm),
                  Text(doc.intro!, style: PfText.bodyMd.copyWith(color: c.onSurface)),
                ],
                for (final s in doc.sections) ...[
                  const SizedBox(height: PfSpace.lg),
                  isFaq ? _FaqTile(section: s) : _Section(section: s),
                ],
              ],
      ),
    );
  }
}

/// Một mục văn bản: chữ chạy thẳng trên nền, không đóng khung để đọc dài không rối.
class _Section extends StatelessWidget {
  final LegalSection section;
  const _Section({required this.section});

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(section.heading, style: PfText.panelTitle.copyWith(color: c.onSurface)),
        ),
        for (final p in section.body)
          Padding(
            padding: const EdgeInsets.only(top: PfSpace.sm),
            child: Text(p, style: PfText.bodyMd.copyWith(color: c.onSurface)),
          ),
      ],
    );
  }
}

class _FaqTile extends StatelessWidget {
  final LegalSection section;
  const _FaqTile({required this.section});

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return PfCard(
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          iconColor: c.accentText,
          collapsedIconColor: c.onSurfaceMeta,
          title: Text(section.heading, style: PfText.titleMd.copyWith(color: c.onSurface)),
          childrenPadding: const EdgeInsets.fromLTRB(PfSpace.lg, 0, PfSpace.lg, PfSpace.lg),
          expandedAlignment: Alignment.centerLeft,
          children: [for (final p in section.body) Text(p, style: PfText.bodyMd.copyWith(color: c.onSurface))],
        ),
      ),
    );
  }
}

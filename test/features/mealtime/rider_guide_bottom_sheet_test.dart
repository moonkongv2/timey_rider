import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:timey_rider/features/mealtime/l10n/app_texts.dart'
    as mealtime_texts;
import 'package:timey_rider/features/mealtime/widgets/avatar/rider_guide_bottom_sheet.dart'
    as mealtime;
import 'package:timey_rider/l10n/app_texts.dart';
import 'package:timey_rider/widgets/avatar/rider_guide_bottom_sheet.dart';

void main() {
  final aiTitles = {
    const Locale('ko'): '1. ChatGPT 등 AI로 이미지 만들기 (추천)',
    const Locale('en'):
        '1. Create an image with AI tools like ChatGPT (recommended)',
    const Locale('ja'): '1. ChatGPTなどのAIで画像を作る（おすすめ）',
    const Locale('es'):
        '1. Crea una imagen con una IA como ChatGPT (recomendado)',
    const Locale('pt', 'BR'):
        '1. Crie uma imagem com uma IA como o ChatGPT (recomendado)',
  };
  const guides = [RiderGuideBottomSheet(), mealtime.RiderGuideBottomSheet()];

  for (final guide in guides) {
    final mode = guide is RiderGuideBottomSheet ? 'legacy' : 'mealtime';
    for (final entry in aiTitles.entries) {
      testWidgets('$mode guide in ${entry.key} at 320 dp and 2× text', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            locale: entry.key,
            supportedLocales: aiTitles.keys,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (context, child) => MediaQuery.withClampedTextScaling(
              minScaleFactor: 2,
              maxScaleFactor: 2,
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (_) => guide,
                  ),
                  child: const Text('Open guide'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open guide'));
        await tester.pumpAndSettle();

        final sheet = find.byWidget(guide);
        final scrollable = find.descendant(
          of: sheet,
          matching: find.byType(Scrollable),
        );
        expect(
          tester.state<ScrollableState>(scrollable).position.extentAfter,
          greaterThan(0),
        );
        final context = tester.element(sheet);
        final texts = AppTexts.of(context).avatarSetup;
        final mealtimeTexts = mealtime_texts.AppTexts.of(context).avatarSetup;
        final isRegularGuide = guide is RiderGuideBottomSheet;
        final prepTitle = isRegularGuide
            ? texts.guidePopupMethodTitle
            : mealtimeTexts.guidePopupMethodTitle;
        final method1Body = isRegularGuide
            ? texts.guidePopupMethod1Body
            : mealtimeTexts.guidePopupMethod1Body;
        final stepLabels = isRegularGuide
            ? [
                texts.customAvatarMode,
                texts.promptCopyTitle,
                texts.copyPromptButton,
                texts.uploadButton,
                texts.reuploadButton,
                texts.compositePreviewTitle,
                texts.confirmAvatarButton,
              ]
            : [
                mealtimeTexts.customAvatarMode,
                mealtimeTexts.promptCopyTitle,
                mealtimeTexts.copyPromptButton,
                mealtimeTexts.uploadButton,
                mealtimeTexts.reuploadButton,
                mealtimeTexts.compositePreviewTitle,
                mealtimeTexts.confirmAvatarButton,
              ];
        for (final label in stepLabels) {
          expect(method1Body, contains(label));
        }
        final sample = find.byType(Image);
        expect(sample, findsOneWidget);
        expect(
          tester.widget<Image>(sample).image,
          const AssetImage('assets/images/rider_sample.webp'),
        );

        final intro = find.text(texts.guidePopupIntro);
        final prep = find.text(prepTitle);
        final ai = find.text(entry.value);
        final steps = find.text(method1Body);
        expect(method1Body, contains('Gemini'));
        final phone = find.text(texts.guidePopupMethod2Title);
        final privacy = find.text(texts.guidePopupSafetyBody);
        expect(
          tester.getTopLeft(intro).dy,
          lessThan(tester.getTopLeft(sample).dy),
        );
        expect(
          tester.getTopLeft(sample).dy,
          lessThan(tester.getTopLeft(prep).dy),
        );
        expect(tester.getTopLeft(prep).dy, lessThan(tester.getTopLeft(ai).dy));
        expect(tester.getTopLeft(ai).dy, lessThan(tester.getTopLeft(steps).dy));
        expect(
          tester.getTopLeft(steps).dy,
          lessThan(tester.getTopLeft(phone).dy),
        );
        expect(
          tester.getTopLeft(phone).dy,
          lessThan(tester.getTopLeft(privacy).dy),
        );
        expect(method1Body, contains(RegExp(r'①[^\n]+\n②[^\n]+\n③')));
        for (final paragraph in tester.renderObjectList<RenderParagraph>(
          find.descendant(of: sheet, matching: find.byType(RichText)),
        )) {
          expect(paragraph.didExceedMaxLines, isFalse);
        }

        final confirm = find.widgetWithText(
          FilledButton,
          texts.guidePopupConfirmButton,
        );
        await tester.ensureVisible(confirm);
        await tester.pumpAndSettle();
        await tester.tap(confirm, warnIfMissed: true);
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
}

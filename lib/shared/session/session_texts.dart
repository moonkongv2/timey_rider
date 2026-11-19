import 'package:flutter/widgets.dart';
import '../../app_mode.dart';

class SessionTexts {
  SessionTexts(BuildContext context)
    : language = Localizations.localeOf(context).languageCode;
  final String language;
  String text(String ko, String en, String ja, String pt, String es) =>
      switch (language) {
        'ko' => ko,
        'ja' => ja,
        'pt' => pt,
        'es' => es,
        _ => en,
      };
  String modeTitle(AppMode mode) => mode == AppMode.mealtime
      ? text('식사 시간', 'Mealtime', '食事の時間', 'Hora da refeição', 'Hora de comer')
      : text(
          '일상 활동',
          'Daily Activities',
          '毎日の活動',
          'Atividades diárias',
          'Actividades diarias',
        );
  String results(int count) => text(
    '확인할 결과 $count개',
    '$count results to review',
    '未確認の結果 $count件',
    '$count resultados para conferir',
    '$count resultados pendientes',
  );
  String get active => text(
    '진행 중인 타이머가 있어요',
    'A timer is already active',
    '進行中のタイマーがあります',
    'Já há um temporizador ativo',
    'Ya hay un temporizador activo',
  );
  String get review => text(
    '타이머 · 결과 확인',
    'Review timer or result',
    'タイマー・結果を確認',
    'Ver temporizador ou resultado',
    'Ver temporizador o resultado',
  );
  String get replace => text(
    '기존 타이머 취소 후 새로 시작',
    'Cancel it and start a new timer',
    '取り消して新しく開始',
    'Cancelar e iniciar outro',
    'Cancelar e iniciar otro',
  );
  String get stay =>
      text('여기에 머무르기', 'Stay here', 'ここにとどまる', 'Ficar aqui', 'Quedarme aquí');
  String get arrived => text(
    '시간이 끝났어요. 결과를 확인해 주세요.',
    'Time is up. Review your result.',
    '時間になりました。結果を確認してください。',
    'O tempo acabou. Confira o resultado.',
    'Se acabó el tiempo. Revisa el resultado.',
  );
  String get mute => text(
    '알람 끄기',
    'Silence alarm',
    'アラームを止める',
    'Silenciar alarme',
    'Silenciar alarma',
  );
  String get saveError => text(
    '저장하지 못했어요. 다시 시도해 주세요.',
    'Could not save. Please try again.',
    '保存できませんでした。もう一度お試しください。',
    'Não foi possível salvar. Tente novamente.',
    'No se pudo guardar. Inténtalo de nuevo.',
  );
  String get wait => text(
    '잠시만 기다려 주세요.',
    'Please wait a moment.',
    '少々お待ちください。',
    'Aguarde um instante.',
    'Espera un momento.',
  );
  String get home => text('홈으로', 'Home', 'ホームへ', 'Início', 'Inicio');
}

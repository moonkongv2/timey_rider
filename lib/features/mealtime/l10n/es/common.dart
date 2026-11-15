// ignore_for_file: annotate_overrides

import '../text_sets.dart';

class EsCommonTexts implements CommonTextSet {
  const EsCommonTexts();

  String get completionSaveError =>
      'No se pudo guardar el resultado. Inténtalo de nuevo.';
  String get retry => 'Reintentar';
  String get appTitle => 'Timey Rider';
  String get apply => 'Aplicar';
  String get cancel => 'Cancelar';
  String get defaultChildName => 'Luca';
  String get complete => 'Listo';
  String get finishPointSemanticLabel => 'punto de llegada';
  String get home => 'Inicio';
  String get notYet => 'Todavía no';
  String get restartRide => 'Empezar otra vez';
  String get settings => 'Ajustes';
  String get start => 'Empezar';
}

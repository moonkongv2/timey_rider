// ignore_for_file: annotate_overrides

import '../text_sets.dart';

class EsModeTexts implements ModeTextSet {
  const EsModeTexts();

  String get mealtimeTitle => "Hora de comer";
  String get dailyTitle => "Actividades diarias";
  String get selectorTitle => "¿Qué hacemos\njuntos hoy?";
  String get selectorSubtitle => "Una pequeña aventura en cada rutina.";
  String get selectorFootnote => "Tu piloto te acompaña en los dos modos.";
  String get mealtimeDescription =>
      "Elige ingredientes y\ndisfruta de la comida.";
  String get dailyDescription =>
      "Acompaña el cepillado,\nel orden, la lectura y el juego.";
  String get mealtimeAction => "Empezar la hora de comer";
  String get dailyAction => "Empezar actividades diarias";
  String get mealtimeHeaderDescription =>
      "Elige ingredientes y disfruta de tu recorrido.";
  String get dailyHeaderDescription =>
      "Del cepillado a la lectura, a tu ritmo.";
  String get mealtimeBadge => "Yamyam";
  String get mealtimeBadgeSemantics =>
      "Yamyam, el modo de comidas de Timey Rider";
  String get timerHome => "Inicio";
  String get timerHomeSemantics =>
      "Volver a Inicio sin cancelar el temporizador";
  String get wait => "Espera un momento.";
  String get active => "Ya hay un temporizador activo";
  String get review => "Ver temporizador o resultado";
  String get openTimer => "Abrir temporizador";
  String get openPausedTimer => "Abrir temporizador en pausa";
  String get chooseSticker => "Elegir una pegatina";
  String get timeIsUp => "Se acabó el tiempo";
  String get replace => "Cancelar e iniciar otro";
  String get stay => "Quedarme aquí";
  String get arrived => "Se acabó el tiempo. Revisa el resultado.";
  String get mute => "Silenciar alarma";
  String get saveError => "No se pudo guardar. Inténtalo de nuevo.";
  String get sharedModesGuideTitle => "Dos modos, un solo Timey Rider";

  List<String> get sharedModesGuideItems => const [
    "Usa los dos botones de modo en Inicio para cambiar directamente. El cambio no cancela el temporizador ni descarta resultados.",
    "Solo puede haber un temporizador activo entre los dos modos. Revisa el temporizador o su resultado antes de iniciar otro.",
    "El piloto y el paquete de vehículos se comparten. Las pegatinas, el historial y las metas son independientes en cada modo. Las compras y la restauración requieren una comprobación para adultos.",
  ];

  List<String> get timerExitGuideItems => const [
    "Toca Inicio en el temporizador para volver al inicio de su modo sin cancelarlo.",
    "Si está en marcha, el tiempo sigue avanzando. Si está en pausa, permanece en pausa. Puedes abrirlo desde el aviso compartido del temporizador.",
    "Si no se puede guardar, sigues en el temporizador. Vuelve a intentarlo desde el mensaje de error. Salir no marca como revisado un resultado pendiente.",
  ];

  String results(int count) =>
      count == 1 ? "1 resultado pendiente" : "$count resultados pendientes";

  String switchTo(String mode) => "Cambiar a $mode";

  String currentMode(String mode) => "Modo actual: $mode";

  String settingsTitle(String mode) => "Ajustes de $mode";
}

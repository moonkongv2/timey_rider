// ignore_for_file: annotate_overrides

import '../text_sets.dart';

class EsAvatarSetupTexts implements AvatarSetupTextSet {
  const EsAvatarSetupTexts();

  String get title => 'Crear el rider de tu peque';
  String get intro =>
      "Crea una imagen de rider para Timey Rider y luego elige aquí la imagen terminada.";
  String get selectedVehicleTitle => 'Vehículo seleccionado';
  String get currentAvatarModeTitle => 'Modo de imagen del rider';
  String get defaultImageMode => 'Usar imagen predeterminada';
  String get customAvatarMode => 'Usar rider personalizado';
  String get copyPromptMessage =>
      'Instrucciones para la IA copiadas. Pégalas en el servicio de IA que uses.';
  String get avatarSaveFailureMessage => 'No se pudo guardar la imagen.';
  String get avatarSavedMessage => 'Rider guardado.';
  String get defaultImageSavedMessage =>
      'Se cambió a la imagen predeterminada.';
  String get missingAvatarWarning =>
      'No se encontró la imagen del rider. Se mostrará la imagen predeterminada.';
  String get vehicleSelectionTitle => 'Vehículo para este rider';
  String get vehicleSelectionSubtitle => 'Instrucciones para la IA';
  String get compositePreviewTitle => 'Vista previa del rider';
  String get compositePreviewSubtitle => '¿Usar este aspecto en Timey Rider?';
  String get defaultPreviewTitle => 'Vista previa predeterminada';
  String get useDefaultImageButton => 'Usar imagen predeterminada';
  String get adjustmentTitle => 'Ajustar posición del rider';
  String get faceSizeLabel => 'Tamaño de la cara';
  String get horizontalPositionLabel => 'Posición horizontal';
  String get verticalPositionLabel => 'Posición vertical';
  String get rotationLabel => 'Inclinación';
  String get resetPositionButton => 'Restablecer posición';
  String get confirmAvatarButton => 'Usar este rider';
  String get guideTitle => 'Guía de imagen del rider';
  String get guideIntro =>
      'La app no recorta caras por sí sola. Prepara una imagen de rider para el vehículo con uno de los métodos de abajo.';
  String get promptCopyTitle => 'Instrucciones para la IA (ejemplo)';
  String get promptHelperText =>
      'Copia las instrucciones para la IA adaptadas al vehículo que has elegido y pégalas en el servicio que uses.';
  String get promptGuideHint =>
      'Copia las instrucciones para la IA que aparecen abajo y pégalas en el servicio que uses.';
  String get promptExpandLabel => 'Mostrar instrucciones para la IA';
  String get promptCollapseLabel => 'Ocultar instrucciones para la IA';
  String get promptToggleSemanticLabel =>
      'Mostrar u ocultar las instrucciones para la IA';
  String get copyPromptButton => 'Copiar instrucciones para la IA';
  String get uploadTitle => 'Importar imagen del rider';
  String get uploadInstructions =>
      'Elige una imagen cuadrada creada con una app de fotos o un servicio externo de IA.\n'
      "Funciona mejor si la cara está centrada sobre fondo transparente.";
  String get uploadingButton => 'Importando';
  String get reuploadButton => 'Elegir de nuevo';
  String get uploadButton => 'Elegir imagen del rider';
  String get selectedImageFallback => 'Imagen del rider seleccionada';
  String get privacyNote =>
      "Esta app no crea imágenes de IA ni sube la foto del niño por sí misma.\n"
      'Elige una imagen terminada desde este dispositivo. Timey Rider la guarda localmente y no la envía a un servidor.\n'
      'Revisa las políticas de fotos y privacidad antes de usar un servicio externo.';

  String get guidePopupTitle => 'Crear el rider de tu peque';
  String get guideReplayTooltip => 'Ver guía de nuevo';
  String get guidePopupMethodTitle => '📸 Cómo preparar una imagen de rider';
  String get guidePopupIntro =>
      '¡Crea un rider único con una foto de tu peque!\n\n'
      'Usa solo la cabeza de tu peque, con la cara y el pelo completos, y quita el cuerpo y el fondo. Lo ideal es centrar la cabeza en una imagen cuadrada. Un fondo transparente hará que quede más natural en el vehículo.';
  String get guidePopupMethod1Title =>
      '1. Crea una imagen con una IA como ChatGPT (recomendado)';
  String get guidePopupMethod1Body =>
      '¡No hace falta tener experiencia editando fotos!\n\n'
      'Prueba un servicio de IA que edite imágenes, como ChatGPT o Gemini. Timey Rider te da las instrucciones para la IA (el prompt) según el vehículo que elijas. Así no tienes que escribirlas.\n\n'
      '① Selecciona «Usar rider personalizado» y elige un vehículo. Abre la tarjeta «Instrucciones para la IA (ejemplo)» y toca «Copiar instrucciones para la IA».\n'
      '② Adjunta la foto de tu peque en el servicio externo de IA y pega el texto copiado para generar la imagen.\n'
      '③ Guarda la imagen y vuelve a Timey Rider. Impórtala con «Elegir imagen del rider» o «Elegir de nuevo». Revisa «Vista previa del rider» y toca «Usar este rider».';
  String get guidePopupMethod2Title => '2. Hazlo tú con el móvil';
  String get guidePopupMethod2Body =>
      'Con el editor de fotos del móvil, recorta la cabeza de tu peque con la cara y el pelo completos y elimina el fondo. Si puedes, centra la cabeza en un recorte cuadrado y guarda la imagen con fondo transparente.';
  String get guidePopupPrivacyTitle =>
      '🔒 ¿Por qué la app no procesa las imágenes automáticamente?';
  String get guidePopupPrivacyBody =>
      "La app importa la imagen del rider que prepares. No genera imágenes con IA ni envía fotos a nuestros servidores.";
  String get guidePopupSafetyTitle =>
      "🛡️ Imágenes y privacidad";
  String get guidePopupSafetyBody =>
      "Las imágenes elegidas se guardan en la app en tu dispositivo y no se suben a nuestros servidores. Las copias de seguridad dependen de los ajustes del dispositivo. Antes de subir una foto a un servicio externo de IA, consulta su política de privacidad.";
  String get guidePopupConfirmButton => 'Confirmar';
}

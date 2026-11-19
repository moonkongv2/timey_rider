// ignore_for_file: annotate_overrides

import '../text_sets.dart';

class EsAvatarSetupTexts implements AvatarSetupTextSet {
  const EsAvatarSetupTexts();

  String get title => 'Crear el rider del peque';
  String get intro =>
      "Crea una imagen de rider para Timey Rider y luego elige aquí la imagen terminada.";
  String get selectedVehicleTitle => 'Vehículo seleccionado';
  String get currentAvatarModeTitle => 'Modo de imagen del rider';
  String get defaultImageMode => 'Usar imagen predeterminada';
  String get customAvatarMode => 'Usar rider personalizado';
  String get copyPromptMessage =>
      'Prompt copiado. Pégalo en un servicio externo de IA para usarlo.';
  String get avatarSaveFailureMessage =>
      'No se pudo guardar la imagen del rider.';
  String get avatarSavedMessage => 'Rider guardado.';
  String get defaultImageSavedMessage =>
      'Se cambió a la imagen predeterminada.';
  String get missingAvatarWarning =>
      'No se encontró la imagen del rider, así que se muestra la predeterminada.';
  String get vehicleSelectionTitle => 'Vehículo para el rider';
  String get vehicleSelectionSubtitle => 'Referencia del prompt';
  String get compositePreviewTitle => 'Vista previa';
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
      'La app no recorta la cara automáticamente. Prepara una imagen del rider con uno de estos métodos.';
  String get promptCopyTitle => 'Prompt de imagen del rider (ejemplo)';
  String get promptHelperText =>
      'Si usas un servicio de IA, copia y pega el prompt adaptado al vehículo elegido.';
  String get promptGuideHint =>
      'Copia el prompt de ejemplo y pégalo en un servicio de IA.';
  String get promptExpandLabel => 'Abrir prompt';
  String get promptCollapseLabel => 'Cerrar prompt';
  String get promptToggleSemanticLabel => 'Abrir y cerrar prompt del rider';
  String get copyPromptButton => 'Copiar prompt';
  String get uploadTitle => 'Importar imagen del rider';
  String get uploadInstructions =>
      'Elige una imagen cuadrada creada con una app de fotos o un servicio externo de IA.\n'
      "Funciona mejor si la cara está centrada sobre fondo transparente.";
  String get uploadingButton => 'Importando';
  String get reuploadButton => 'Elegir de nuevo';
  String get uploadButton => 'Elegir imagen del rider';
  String get selectedImageFallback => 'Imagen de rider seleccionada';
  String get privacyNote =>
      "Esta app no crea imágenes de IA ni sube la foto del niño por sí misma.\n"
      'Elige una imagen terminada desde este dispositivo. Timey Rider la guarda localmente y no la envía a un servidor.\n'
      'Revisa las políticas de fotos y privacidad antes de usar un servicio externo.';

  String get guidePopupTitle => 'Guía para crear el rider';
  String get guideReplayTooltip => 'Ver guía de nuevo';
  String get guidePopupMethodTitle => '📸 Cómo preparar la imagen';
  String get guidePopupMethodIntro =>
      'La app no tiene recorte automático de cara. Prepara una imagen del rostro del peque que encaje en el vehículo, como en el ejemplo.';
  String get guidePopupMethod1Title => '1. Usar la app de fotos del teléfono';
  String get guidePopupMethod1Body =>
      'Usa la función de recortar sujeto o quitar fondo de Galaxy, iPhone u otra app de fotos para guardar solo la cara del peque en un formato cercano al cuadrado.';
  String get guidePopupMethod2Title => '2. Usar un servicio de IA';
  String get guidePopupMethod2Body =>
      'Elige una imagen cuadrada de rider creada con un servicio externo de IA.';
  String get guidePopupPrivacyTitle =>
      '🔒 ¿Por qué la app no procesa la imagen automáticamente?';
  String get guidePopupPrivacyBody =>
      "La app importa la imagen del rider que prepares. No genera imágenes con IA ni envía fotos a nuestros servidores.";
  String get guidePopupSafetyTitle => "🛡️ Imágenes y privacidad";
  String get guidePopupSafetyBody =>
      "Las imágenes elegidas se guardan en la app en tu dispositivo y no se suben a nuestros servidores. Las copias de seguridad dependen de los ajustes del dispositivo. Revisa la política de privacidad antes de proporcionar fotos a un servicio externo.";
  String get guidePopupConfirmButton => 'Confirmar';
}

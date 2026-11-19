// ignore_for_file: annotate_overrides

import '../text_sets.dart';

class PtBrAvatarSetupTexts implements AvatarSetupTextSet {
  const PtBrAvatarSetupTexts();

  String get title => 'Criar o rider da criança';
  String get intro =>
      "Crie uma imagem de rider para o Timey Rider e depois escolha aqui a imagem pronta.";
  String get selectedVehicleTitle => 'Veículo selecionado';
  String get currentAvatarModeTitle => 'Modo da imagem do rider';
  String get defaultImageMode => 'Usar imagem padrão';
  String get customAvatarMode => 'Usar rider personalizado';
  String get copyPromptMessage =>
      'Prompt copiado. Cole em um serviço externo de IA para usar.';
  String get avatarSaveFailureMessage =>
      'Não foi possível salvar a imagem do rider.';
  String get avatarSavedMessage => 'Rider salvo.';
  String get defaultImageSavedMessage => 'Mudou para a imagem padrão.';
  String get missingAvatarWarning =>
      'A imagem do rider não foi encontrada, então a imagem padrão será exibida.';
  String get vehicleSelectionTitle => 'Veículo do rider';
  String get vehicleSelectionSubtitle => 'Referência do prompt';
  String get compositePreviewTitle => 'Prévia';
  String get compositePreviewSubtitle => 'Usar este visual no Timey Rider?';
  String get defaultPreviewTitle => 'Prévia da imagem padrão';
  String get useDefaultImageButton => 'Usar imagem padrão';
  String get adjustmentTitle => 'Ajustar posição do rider';
  String get faceSizeLabel => 'Tamanho do rosto';
  String get horizontalPositionLabel => 'Posição horizontal';
  String get verticalPositionLabel => 'Posição vertical';
  String get rotationLabel => 'Inclinação';
  String get resetPositionButton => 'Redefinir posição';
  String get confirmAvatarButton => 'Usar este rider';
  String get guideTitle => 'Guia da imagem do rider';
  String get guideIntro =>
      'O app não recorta o rosto automaticamente. Prepare uma imagem do rider usando um dos métodos abaixo.';
  String get promptCopyTitle => 'Prompt da imagem do rider (exemplo)';
  String get promptHelperText =>
      'Ao usar um serviço de IA, copie e cole o prompt adaptado ao veículo escolhido.';
  String get promptGuideHint =>
      'Copie o prompt de exemplo abaixo e cole em um serviço de IA.';
  String get promptExpandLabel => 'Abrir prompt';
  String get promptCollapseLabel => 'Fechar prompt';
  String get promptToggleSemanticLabel => 'Abrir e fechar prompt do rider';
  String get copyPromptButton => 'Copiar prompt';
  String get uploadTitle => 'Importar imagem do rider';
  String get uploadInstructions =>
      'Escolha uma imagem quadrada feita com app de fotos ou serviço externo de IA.\n'
      "Funciona melhor quando o rosto está centralizado em fundo transparente.";
  String get uploadingButton => 'Importando';
  String get reuploadButton => 'Escolher de novo';
  String get uploadButton => 'Escolher imagem do rider';
  String get selectedImageFallback => 'Imagem de rider selecionada';
  String get privacyNote =>
      "Este app não cria imagens de IA nem envia a foto da criança por conta própria.\n"
      'Escolha uma imagem pronta deste dispositivo. O Timey Rider salva localmente e não envia para um servidor.\n'
      'Confira as políticas de fotos e privacidade antes de usar um serviço externo.';

  String get guidePopupTitle => 'Guia para criar o rider';
  String get guideReplayTooltip => 'Ver guia de novo';
  String get guidePopupMethodTitle => '📸 Como preparar a imagem';
  String get guidePopupMethodIntro =>
      'O app não tem recorte automático de rosto. Prepare uma imagem do rosto da criança que encaixe no veículo, como no exemplo.';
  String get guidePopupMethod1Title => '1. Usar o app de fotos do celular';
  String get guidePopupMethod1Body =>
      'Use a função de recortar pessoa ou remover fundo no Galaxy, iPhone ou outro app de fotos para salvar apenas o rosto da criança em um formato perto do quadrado.';
  String get guidePopupMethod2Title => '2. Usar um serviço de IA';
  String get guidePopupMethod2Body =>
      'Escolha uma imagem quadrada de rider criada com um serviço externo de IA.';
  String get guidePopupPrivacyTitle =>
      '🔒 Por que o app não processa a imagem automaticamente?';
  String get guidePopupPrivacyBody =>
      "O app importa a imagem do rider que você preparar. Não gera imagens com IA nem envia fotos aos nossos servidores.";
  String get guidePopupSafetyTitle => "🛡️ Imagens e privacidade";
  String get guidePopupSafetyBody =>
      "As imagens escolhidas ficam no armazenamento do app no dispositivo e não são enviadas aos nossos servidores. Os backups dependem das configurações do dispositivo. Consulte a política de privacidade antes de fornecer fotos a um serviço externo.";
  String get guidePopupConfirmButton => 'Confirmar';
}

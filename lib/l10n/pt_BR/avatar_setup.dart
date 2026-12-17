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
      'Instruções para a IA copiadas. Cole no serviço de IA que você usar.';
  String get avatarSaveFailureMessage => 'Não foi possível salvar a imagem.';
  String get avatarSavedMessage => 'Rider salvo.';
  String get defaultImageSavedMessage => 'Mudou para a imagem padrão.';
  String get missingAvatarWarning =>
      'Imagem do rider não encontrada. A imagem padrão será exibida.';
  String get vehicleSelectionTitle => 'Veículo deste rider';
  String get vehicleSelectionSubtitle => 'Instruções para a IA';
  String get compositePreviewTitle => 'Prévia do rider';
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
      'O app não recorta rostos sozinho. Prepare uma imagem de rider para o veículo usando um dos métodos abaixo.';
  String get promptCopyTitle => 'Instruções para a IA (exemplo)';
  String get promptHelperText =>
      'Copie as instruções para a IA que correspondem ao veículo escolhido e cole no serviço que você usar.';
  String get promptGuideHint =>
      'Copie as instruções para a IA abaixo e cole no serviço que você usar.';
  String get promptExpandLabel => 'Mostrar instruções para a IA';
  String get promptCollapseLabel => 'Ocultar instruções para a IA';
  String get promptToggleSemanticLabel =>
      'Mostrar ou ocultar as instruções para a IA';
  String get copyPromptButton => 'Copiar instruções para a IA';
  String get uploadTitle => 'Importar imagem do rider';
  String get uploadInstructions =>
      'Escolha uma imagem quadrada feita com app de fotos ou serviço externo de IA.\n'
      "Funciona melhor quando o rosto está centralizado em fundo transparente.";
  String get uploadingButton => 'Importando';
  String get reuploadButton => 'Escolher de novo';
  String get uploadButton => 'Escolher imagem do rider';
  String get selectedImageFallback => 'Imagem do rider selecionada';
  String get privacyNote =>
      "Este app não cria imagens de IA nem envia a foto da criança por conta própria.\n"
      'Escolha uma imagem pronta deste dispositivo. O Timey Rider salva localmente e não envia para um servidor.\n'
      'Confira as políticas de fotos e privacidade antes de usar um serviço externo.';

  String get guidePopupTitle => 'Criar o rider da criança';
  String get guideReplayTooltip => 'Ver guia novamente';
  String get guidePopupMethodTitle => '📸 Como preparar uma imagem de rider';
  String get guidePopupIntro =>
      'Crie um rider único com uma foto do seu filho!\n\n'
      'Para criar o rider, remova o fundo e o corpo da foto, deixando apenas o rosto da criança.';
  String get guidePopupMethod1Title =>
      '1. Crie uma imagem com uma IA como o ChatGPT (recomendado)';
  String get guidePopupMethod1Body =>
      'Tudo bem se você não tem prática com edição de fotos!\n\n'
      'Use um serviço de IA que edite imagens, como ChatGPT ou Gemini, para criar uma imagem do rosto da criança.\n\n'
      'Na próxima etapa, vamos fornecer as instruções para a IA (o prompt) criar uma imagem que combine com o rider escolhido. É só copiar o texto e usar.\n\n'
      '① Copie as instruções para a IA do seu rider\n② Envie a foto da criança e o texto copiado para a IA\n③ Salve a imagem pronta';
  String get guidePopupMethod2Title => '2. Faça você mesmo pelo celular';
  String get guidePopupMethod2Body =>
      'Também dá para fazer sem IA. Use os recursos de edição de fotos e remoção de fundo do celular para recortar apenas o rosto da criança.';
  String get guidePopupPrivacyTitle =>
      '🔒 Por que o app não processa as imagens automaticamente?';
  String get guidePopupPrivacyBody =>
      "O app importa a imagem do rider que você preparar. Não gera imagens com IA nem envia fotos aos nossos servidores.";
  String get guidePopupSafetyTitle =>
      "🛡️ Imagens e privacidade";
  String get guidePopupSafetyBody =>
      "As imagens escolhidas ficam no armazenamento do app no dispositivo e não são enviadas aos nossos servidores. Os backups dependem das configurações do dispositivo. Antes de enviar uma foto a um serviço externo de IA, consulte a política de privacidade do serviço.";
  String get guidePopupConfirmButton => 'Confirmar';
}

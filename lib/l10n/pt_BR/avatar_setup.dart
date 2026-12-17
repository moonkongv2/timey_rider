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
      'Use só a cabeça da criança, com o rosto e o cabelo inteiros, e remova o corpo e o fundo. De preferência, centralize a cabeça em uma imagem quadrada. Com fundo transparente, ela fica mais natural no veículo.';
  String get guidePopupMethod1Title =>
      '1. Crie uma imagem com uma IA como o ChatGPT (recomendado)';
  String get guidePopupMethod1Body =>
      'Tudo bem se você não tem prática com edição de fotos!\n\n'
      'Experimente um serviço de IA que edite imagens, como o ChatGPT ou o Gemini. O Timey Rider fornece as instruções para a IA (o prompt) de acordo com o veículo escolhido. Você não precisa escrever nada.\n\n'
      '① Selecione “Usar rider personalizado” e escolha um veículo. Abra o cartão “Instruções para a IA (exemplo)” e toque em “Copiar instruções para a IA”.\n'
      '② No serviço externo de IA, anexe a foto da criança e cole o texto copiado para gerar a imagem.\n'
      '③ Salve a imagem e volte ao Timey Rider. Importe-a com “Escolher imagem do rider” ou “Escolher de novo”. Confira “Prévia do rider” e toque em “Usar este rider”.';
  String get guidePopupMethod2Title => '2. Faça você mesmo pelo celular';
  String get guidePopupMethod2Body =>
      'Use o editor de fotos do celular para recortar a cabeça da criança com o rosto e o cabelo inteiros e apagar o fundo. Se possível, centralize a cabeça em um recorte quadrado e salve a imagem com fundo transparente.';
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

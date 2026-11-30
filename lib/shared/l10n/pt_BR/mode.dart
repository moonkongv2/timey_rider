// ignore_for_file: annotate_overrides

import '../text_sets.dart';

class PtBrModeTexts implements ModeTextSet {
  const PtBrModeTexts();

  String get mealtimeTitle => "Hora da refeição";
  String get dailyTitle => "Atividades diárias";
  String get selectorTitle => "O que vamos fazer\njuntos hoje?";
  String get selectorSubtitle => "Uma pequena aventura em cada rotina.";
  String get selectorFootnote => "Seu piloto acompanha você nos dois modos.";
  String get mealtimeDescription =>
      "Escolha os ingredientes\ne aproveite a refeição.";
  String get dailyDescription =>
      "Companhia para escovar\nos dentes, ler, brincar e arrumar.";
  String get mealtimeAction => "Começar a hora da refeição";
  String get dailyAction => "Começar as atividades diárias";
  String get mealtimeHeaderDescription =>
      "Escolha ingredientes e aproveite seu percurso.";
  String get dailyHeaderDescription => "Da escovação à leitura, no seu ritmo.";
  String get mealtimeBadge => "Yamyam";
  String get mealtimeBadgeSemantics =>
      "Yamyam, o modo de refeições do Timey Rider";
  String get timerHome => "Início";
  String get timerHomeSemantics =>
      "Voltar ao início sem cancelar o temporizador";
  String get wait => "Aguarde um instante.";
  String get active => "Já há um temporizador ativo";
  String get review => "Ver temporizador ou resultado";
  String get openTimer => "Abrir cronômetro";
  String get openPausedTimer => "Abrir cronômetro pausado";
  String get chooseSticker => "Escolher um adesivo";
  String get timeIsUp => "O tempo acabou";
  String get replace => "Cancelar e iniciar outro";
  String get stay => "Ficar aqui";
  String get arrived => "O tempo acabou. Confira o resultado.";
  String get mute => "Silenciar alarme";
  String get saveError => "Não foi possível salvar. Tente novamente.";
  String get sharedModesGuideTitle => "Dois modos, um só Timey Rider";

  List<String> get sharedModesGuideItems => const [
    "Use os dois botões de modo na tela inicial para alternar diretamente. A troca não cancela o temporizador nem descarta resultados.",
    "Só pode haver um temporizador ativo entre os dois modos. Confira o temporizador ou o resultado antes de iniciar outro.",
    "O piloto e o pacote de veículos são compartilhados. Adesivos, histórico e metas ficam separados por modo. Compras e restauração exigem a verificação de um responsável.",
  ];

  List<String> get timerExitGuideItems => const [
    "Toque em Início no temporizador para voltar à tela inicial do modo sem cancelar.",
    "Se estiver em andamento, o tempo continua passando. Se estiver pausado, continua pausado. Abra novamente pelo aviso compartilhado do temporizador.",
    "Se não for possível salvar, você fica na tela do temporizador. Tente novamente pela mensagem de erro. Sair não marca um resultado pendente como conferido.",
  ];

  String results(int count) => count == 1
      ? "1 resultado para conferir"
      : "$count resultados para conferir";

  String switchTo(String mode) => "Mudar para $mode";

  String currentMode(String mode) => "Modo atual: $mode";

  String settingsTitle(String mode) => "Configurações de $mode";
}

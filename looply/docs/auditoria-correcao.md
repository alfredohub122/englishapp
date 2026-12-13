# BrowseIt — auditoria e correções

## Alterações aplicadas

- Navegação principal Início/Ferramentas/Perfil sem transição animada; a
  transformação Container Transform da grelha de abas foi preservada.
- Popup nativo do browser mantém animação própria e ancoragem ao botão de menu.
- Ajuste de 2 dp nos controlos Home/Mais/Menu, com base na densidade do Android.
- URLs HTTP/HTTPS permanecem dentro do WebView, incluindo formulários de login,
  cookies e redirecionamentos normais. Esquemas externos (por exemplo `tel:` e
  `mailto:`) continuam a ser tratados separadamente.
- Modais Flutter, diálogos nativos de confirmação/permissão, ações contextuais
  sobre imagens/links e pré-visualizações aproximados ao Paper-Sheet partilhado,
  com indicador superior, ancoragem inferior e ajuste ao teclado.
- All Sites e Adicionar Site usam a superfície de modal comum; o escurecimento
  do fundo do modal Adicionar Site foi aumentado.
- Ícones Flutter e Kotlin passam a resolver para SVGs locais centralizados em
  `assets/icons/svg/`; Flutter e Android reutilizam os mesmos ficheiros Solar.
- Carregamento SVG Flutter e leitura da origem SVG Android ficam em cache.
- Ícones de autenticação e publicação foram redimensionados; a publicação já
  não tem círculo decorativo e conserva uma área de toque de 44 dp.
- Feed convertido para `SliverList` com construção preguiçosa, reduzindo a
  montagem antecipada de artigos.
- Motor de IA atual pede 99 camadas GPU a todos os modelos GGUF através de
  `llama.cpp`/Vulkan e só tenta CPU como fallback de compatibilidade.

## Correção adicional após o Build #63

- Corrigido `browseit_ai_screen.dart`: import explícito de `looply_dialog.dart` e
  reconstrução do modal de pesquisa de conversas guardadas, que tinha um fecho
  de parênteses inválido e impedia a compilação Flutter.
- Os modais nativos de `OrbitBrowserActivity.kt` agora partilham o construtor
  `createOrbitPaperSheet`, incluindo handle, superfície opaca, cantos superiores,
  clipping e elevação. Abrange os diálogos de endereço e de informação, os
  `alert/confirm/prompt` JavaScript, o código-fonte, as folhas de zoom/leitura,
  o menu contextual de links/imagens e as pré-visualizações de página/média.
- Os diálogos nativos de confirmação e de ações do `MainActivity.kt` continuam a
  usar o layout Paper-Sheet nativo (`dialog_native.xml`), com handle, ações
  funcionais, dim, cores de barras do sistema e ajuste ao teclado.
- O `PopupWindow` do menu do browser não foi convertido em modal: continua
  ancorado ao botão e mantém a animação própria de popup.
- A geometria dos diálogos é reaplicada depois de `Dialog.show()`, para evitar
  que o Android substitua a largura/ancoragem inferior configuradas antes de
  anexar a janela. O ajuste respeita o inset da barra de navegação e o teclado.
- O workflow `.github/workflows/build.yml` foi preservado no ZIP atualizado.

## Limitações que não podem ser declaradas como verificadas

- Este checkout usa `llama_flutter_android`/GGUF/llama.cpp; não contém o runtime
  MLC/TVM nem as bibliotecas nativas OpenCL específicas de cada modelo. Por isso
  não foi introduzido um `ModelManager` MLC fictício nem um `mlc-package-config`
  que não pudesse carregar os modelos existentes.
- O fallback CPU poderá ser usado quando Vulkan não estiver disponível ou falhar.
- A autenticação de websites comuns permanece no WebView. Alguns fornecedores,
  incluindo fluxos OAuth Google, podem bloquear autenticação em WebViews
  incorporadas por política do próprio fornecedor; o browser não contorna essa
  proteção nem simula autenticação.
- A compilação Flutter/Android não foi validada neste ambiente: Flutter/Dart e
  Android SDK não estão instalados e o Gradle local não encontra a dependência
  Pub `m3e_haptics` no cache. É necessário executar `flutter pub get` e depois
  compilar num ambiente Flutter/Android configurado.
- Não houve teste manual em dispositivo físico; frequência real de 60/90/120 Hz,
  comportamento dos drivers Vulkan e fluxos de login de cada website precisam
  de validação no hardware e nos respetivos serviços.
- A coleção SVG já presente no ZIP foi centralizada e reutilizada. Não foi
  possível descarregar uma atualização remota do pacote npm nesta sessão, pois
  o acesso externo de rede do ambiente de execução está indisponível. O script
  versionado em `tools/download_solar_icons.py` permite atualizar o conjunto
  num ambiente com rede.

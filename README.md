# BrowseIt — Kotlin Android Browser

Projeto Android nativo, sem Flutter, Dart, React Native ou interface Web/HTML. Toda a interface e a lógica da aplicação são escritas em Kotlin e Views Android.

## O que já está incluído

- Navegador baseado no Android System WebView.
- Página inicial nativa com atalhos e histórico recente.
- Abas múltiplas, persistência das abas normais e separação visual das abas privadas.
- Navegação para trás/avançar, atualização, pesquisa e introdução de URL.
- Favoritos e histórico guardados localmente.
- Transferências através do Android DownloadManager.
- Bloqueador de anúncios nativo, com regras carregadas e atualizadas em segundo plano.
- Suporte a UserScripts com metadados `==UserScript==`, ativar/desativar e remover scripts.
- Modo privado, modo desktop, tema claro/escuro e limpeza de dados de navegação.
- Ícones vetoriais no estilo Material Rounded, sem dependência de Flutter.
- Tratamento de ligações HTTP/HTTPS externas e abertura de esquemas compatíveis com outras aplicações.
- GitHub Actions em `.github/workflows/android.yml` para compilar APKs automaticamente.

O suporte a UserScripts é um sistema nativo limitado a scripts de conteúdo; não é um runtime completo de extensões Chrome/WebExtensions.

## Abrir e compilar

1. Extraia o ZIP.
2. Abra a pasta `BrowseItKotlin` no Android Studio.
3. Aguarde a sincronização do Gradle e instale o SDK Android 36, caso seja solicitado.
4. Execute a configuração `app` num dispositivo ou emulador Android.

Também pode compilar pela linha de comandos:

```bash
./gradlew :app:assembleDebug
```

O primeiro uso do `gradlew` descarrega a distribuição Gradle 8.13. O workflow GitHub Actions instala a mesma versão e gera os APKs de debug e release.

## APKs gerados

- Debug: `app/build/outputs/apk/debug/app-debug.apk` — pronto para instalação de teste.
- Release: `app/build/outputs/apk/release/app-release-unsigned.apk` — compilado, mas ainda precisa de assinatura própria antes de distribuição pública.

## Identidade do aplicativo

- Nome: `BrowseIt`
- Application ID: `com.looply.browser.app`
- Min SDK: Android 7.0 (API 24)
- Compile / Target SDK: 36
- Java / Kotlin target: 17

## Configuração do workflow

O workflow é executado em `push` para `main`/`master`, em Pull Requests e manualmente pelo separador **Actions** do GitHub. Os dois APKs são publicados como artefacto de build.

Para publicar na Play Store, crie uma chave de assinatura própria e configure uma signing config no projeto. O artefacto release criado pelo workflow está intencionalmente sem assinatura privada.

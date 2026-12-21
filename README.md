# BrowseIt — Kotlin nativo

Projeto Android independente, sem Flutter e sem interface HTML. A tela Explore é a entrada da aplicação e reproduz a referência fornecida, usando ícones desenhados em Kotlin/Canvas.

## O que está incluído

- Explore com o seletor Files / Tools compacto no appbar, pré-visualização de notícias e cartão musical do mesmo tamanho, categorias de ficheiros e navegação inferior. O cabeçalho não mostra o rótulo Recent.
- Motor Orbit baseado em Android WebView com navegação, abas independentes, modo privado, favoritos, histórico, downloads, bloqueio de anúncios, UserScripts, leitor e ferramentas de página.
- Ícones vetoriais desenhados em Kotlin; não há FlutterInjector, AndroidSVG, SVGs ou imagens Base64 para os ícones.
- Imagens Recent e Music mantidas como PNGs normais em `res/drawable-nodpi`.
- GitHub Actions configurado para gerar e publicar **um único APK Release assinado**.

## APK direto

Após uma execução bem-sucedida do workflow, o mesmo link fica disponível em:

`https://github.com/alfredohub122/englishapp/releases/download/browseit-latest/BrowseIt.apk`

A assinatura atual usa a chave de debug gerada pelo Android Gradle Plugin para permitir instalação direta sem exigir secrets de keystore. Para atualizar uma instalação existente, a chave de assinatura tem de permanecer a mesma; numa distribuição pública permanente, substitua-a por uma chave de release privada guardada como secret do GitHub.

## Compilação

O workflow usa Java 17, Gradle 8.13 e Android SDK 36 e compila apenas `:app:assembleRelease`. Não compila nem publica APK Debug separado.


## Nota sobre a compilação desta entrega

O ambiente onde este projeto foi preparado não contém Android SDK nem Gradle local. O workflow do GitHub configura essas ferramentas, compila apenas o APK Release e publica o ficheiro `BrowseIt.apk` no endereço direto indicado acima. A integração GitHub desta sessão tem permissão de leitura, não de escrita; por isso, o novo workflow ainda precisa de ser colocado na branch do repositório e executado para gerar a versão descarregável.

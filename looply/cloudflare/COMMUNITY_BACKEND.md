# BrowseIt Community — backend de produção

## Recursos já criados na conta Cloudflare

O backend de publicação utilizado pela aplicação está publicado e ligado à base D1 existente:

- Worker: `browseit-community`
- URL: `https://browseit-community.browseit-community.workers.dev`
- D1: `browseit-users`
- Binding D1 do Worker: `DB`
- Variável `OWNER_EMAIL`: `alfredopjonas@gmail.com`
- Variável `GOOGLE_WEB_CLIENT_ID`: Client ID Web do projeto Google Cloud `browseit-513614`

A aplicação utiliza este URL por omissão. O workflow também o fornece através de `BROWSEIT_WORKER_URL`, pelo que não é necessário criar outro Worker nem outra base de dados. O workflow fixa Flutter 3.50.1 (em vez de 3.50.0) para incluir as correções Android documentadas no hotfix 3.50.1.

## Funcionalidades da API

| Método | Endpoint | Utilização |
|---|---|---|
| GET | `/health` | Verificar o serviço |
| POST | `/api/v1/auth/challenge` | Criar nonce de autenticação Google |
| POST | `/api/v1/auth/google` | Validar Google ID token e criar sessão de utilizador + sessão editorial |
| POST | `/api/v1/editorial/register` | Criar conta por email e palavra-passe |
| POST | `/api/v1/editorial/login` | Entrar por email e palavra-passe |
| GET | `/api/v1/editorial/me` | Validar sessão editorial |
| GET | `/api/v1/feed` | Listar publicações públicas |
| GET | `/api/v1/posts` | Listar publicações do autor autenticado e publicações públicas |
| POST | `/api/v1/posts` | Publicar um post/artigo ou guardar como rascunho |
| GET | `/api/v1/posts/{id}/comments` | Ler comentários |
| POST | `/api/v1/posts/{id}/comments` | Publicar comentário |
| GET/POST | `/api/v1/posts/{id}/like` | Consultar ou alternar gosto |
| POST | `/api/v1/posts/{id}/repost` | Republicar |
| POST | `/api/v1/posts/{id}/view` | Registar visualização |
| POST | `/api/v1/authors/{id}/subscribe` | Seguir autor |
| POST | `/api/v1/editorial/invites` | Criar convite editorial (owner/editor) |
| POST | `/api/v1/editorial/accept-invite` | Aceitar convite editorial |

O Worker usa dois tokens separados. `sessionToken` serve para os dados pessoais e cópias de segurança; `editorialToken` serve para publicar e interagir com artigos. Ambos são guardados pelo app em armazenamento seguro Android e ambos são revogados no logout.

## Primeiro administrador e restantes autores

O email definido em `OWNER_EMAIL` recebe o papel `owner` quando entra através de Google, desde que ainda não exista outro proprietário. Assim, o primeiro acesso administrativo deve ser feito com `alfredopjonas@gmail.com` através do Google Sign-In e com a conta autorizada em **Test users** enquanto o consentimento OAuth estiver em modo de testes.

O registo por email cria uma conta `author` e requer palavra-passe com pelo menos 10 caracteres. Para registar o email principal como proprietário por email, a API exige o código inicial de ativação (`ownerSetupCode`). O código original não está guardado no projeto. Não remover esta verificação: ela impede que uma pessoa que conheça o endereço do proprietário reivindique a conta administrativa sem prova adicional.

A API atual não implementa verificação de endereço de email nem envio de códigos por email. As contas de equipa podem registar-se como autores e começar a publicar; o proprietário pode gerir convites editoriais depois de iniciar sessão.

## Publicações e imagens

- Os posts públicos aparecem em `/api/v1/feed`.
- As publicações privadas são devolvidas apenas pelo endpoint autenticado `/api/v1/posts` do próprio autor.
- O endpoint de publicação aceita `postType`, `title`, `summary`, `content`, `contentFormat`, `category`, `visibility`, `status` e dados opcionais da imagem.
- O Worker aceita JPEG, PNG, WebP e GIF. O limite atual da imagem é aproximadamente 1,3 MB por ficheiro. Atenção: nesta versão, o endpoint `/media/{id}` ainda é público; por isso, não uses a visibilidade `privada` como proteção para imagens sensíveis. O texto privado não aparece no feed público, mas uma URL de imagem conhecida pode ser aberta.
- Gostos, comentários, republicações e visualizações ficam persistidos na D1. Uma republicação cria também uma nova entrada pública no feed, identificada internamente como `repost` e com referência à publicação original; repetir a mesma ação não cria outra entrada para o mesmo autor e artigo.

## Agendamento

Não existe um Cron Trigger ativo nesta instalação. A função `scheduled` atual não executa publicação programada; os posts publicados pela aplicação são publicados imediatamente. Não configurar um agendamento fictício até existir uma rotina de publicação agendada implementada e testada.

## Atenção ao Worker legado no repositório

A pasta `cloudflare/worker/` contém o Worker antigo `browseit-auth` (autenticação/backup e agregação de notícias) e um `wrangler.jsonc` com identificadores de exemplo. **Não executar `wrangler deploy` nessa pasta apontando para `browseit-community`**: isso poderia substituir o backend de comunidade que já está publicado. A app usa o Worker `browseit-community` documentado acima.

## Atualização aplicada ao Worker

Em 13 de dezembro de 2026, o Worker de produção recebeu uma nova versão sem alterar a D1 ou os bindings existentes. A ação de republicar deixou de ser apenas um contador: passou a criar uma nova entrada `repost` no feed público, mantendo os dados do artigo original e identificando o autor que o republicou. A mesma conta não cria entradas duplicadas ao repetir a ação.

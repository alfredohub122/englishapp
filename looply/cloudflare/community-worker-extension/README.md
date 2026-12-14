# BrowseIt Community Worker — extensão social/administração/IA

Esta pasta contém a extensão versionada do Worker `browseit-community` usada pelo app Flutter e pelo painel administrativo.

## Estado da produção

A extensão `0004_social_management.js` foi publicada no Worker de produção em 14-12-2026. As publicações preservaram as bindings e os secrets já existentes. O Worker principal foi endurecido: criação, edição e eliminação através das rotas normais `/api/v1/posts` estão bloqueadas para todas as contas; a publicação e eliminação são exclusivas do painel administrativo, através das rotas `/api/v1/admin/posts` protegidas pela sessão da chave administrativa. Gostos e comentários continuam ativos. Votos, seguir autores e republicações foram desativados.

O ficheiro `0004_social_management.sql` documenta o esquema D1 adicional. A migração já foi aplicada à base `browseit-users` de produção em 14-12-2026. **Não voltes a executar os `ALTER TABLE` comentados nesse ficheiro na base de produção**, pois as colunas já existem.

## Rotas adicionadas

- `PUT /api/v1/me/profile` e `GET /api/v1/me/profile`: dados pessoais, avatar Google e estado de verificação.
- `GET /api/v1/me/monetization`: consulta a elegibilidade e o livro de recompensas.
- `POST /api/v1/admin/users/:id/monetization`: ativa/desativa monetização para um utilizador específico; só painel administrativo.
- `GET /api/v1/admin/users`: inclui estado de monetização e verificação.
- `GET /api/v1/admin/posts`, `POST /api/v1/admin/posts` e `DELETE /api/v1/admin/posts/:id`: listar, publicar e eliminar artigos pelo painel administrativo.
- `POST /api/v1/admin/notifications`: envia mensagens internas a todos os utilizadores ou a uma conta específica.
- `GET /api/v1/notifications`, `PATCH /api/v1/notifications/:id/read` e `POST /api/v1/notifications/read-all`: caixa de entrada do utilizador.
- `GET /api/v1/feed` e `GET /api/v1/posts`: inclui avatar Google do autor e indicação `is_mine`.
- `GET /api/v1/users/:id/profile`: perfil público do autor.
- `POST /api/v1/ai/search`: pesquisa web com Serper, consulta imagens, gera resposta com `openrouter/free` e guarda a conversa e as mensagens em D1.

## Secrets do Worker

- `OPENROUTER_API_KEY`: já está configurada como secret no Worker. O endpoint seleciona `openrouter/free`, não um modelo pago.
- `SERPER_API_KEY`: ainda precisa de ser configurada como secret no Worker para a pesquisa web funcionar. Não coloques o token no código, no APK ou neste repositório.

O endpoint IA devolve HTTP 503 até `SERPER_API_KEY` estar definida. O código e o ecrã do app já estão preparados para esse secret.

## Regras de publicação e interação

- As contas normais (`author`) não podem criar artigos através de `/api/v1/posts`.
- Só a chave/sessão administrativa pode publicar, editar/gerir e eliminar artigos através do painel administrativo.
- Todas as contas de utilizador podem ler o feed, gostar e comentar. Rotas normais de criar, editar, eliminar, votar, seguir e republicar estão bloqueadas.
- O app não inclui compositor, analytics de criador nem ecrã de publicações próprias.
- A monetização é uma autorização por conta e um registo interno; não é integração de pagamentos nem promessa de pagamento automático.

## Notificações

As notificações são mensagens persistentes numa caixa de entrada com assunto, remetente, categoria, data e estado de leitura. O utilizador pode abrir a mensagem e marcar como lida. **Isto não envia emails SMTP nem notificações push Android**; esses canais exigem serviços de entrega adicionais.

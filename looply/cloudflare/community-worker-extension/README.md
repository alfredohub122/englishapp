# BrowseIt Community Worker — extensão social/administração/IA

Esta pasta contém a extensão versionada do Worker `browseit-community` usada pelo app Flutter e pelo painel administrativo.

## Estado da produção

A extensão `0004_social_management.js` foi publicada no Worker de produção em 14-12-2026. As publicações preservaram as bindings e os secrets já existentes. A extensão também protege as rotas normais: criação, edição e eliminação através de `/api/v1/posts` estão bloqueadas para todas as contas; a publicação e eliminação são exclusivas do painel administrativo, através das rotas `/api/v1/admin/posts` protegidas pela sessão da chave administrativa. Gostos e comentários continuam ativos. Votos, seguir autores e republicações foram desativados.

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
- `POST /api/v1/ai/search`: faz no máximo uma pesquisa textual Serper por pergunta, entrega até 50 fontes ao app e envia apenas as 12 primeiras ao OpenRouter para controlar o tamanho do contexto. Guarda a conversa e as mensagens em D1.
- `POST /api/v1/ai/images`: pesquisa imagens apenas quando a pessoa abre a tab Imagens; devolve no máximo 100 resultados. Não é chamada durante a pesquisa textual.

## Secrets do Worker

- `OPENROUTER_API_KEY`: já está configurada como secret no Worker. O endpoint seleciona `openrouter/free`, não um modelo pago.
- `SERPER_API_KEY`: configurada como secret no Worker de produção. Não coloques o token no código, no APK ou neste repositório.

## Limites e poupança de créditos Serper

- Uma única chamada a `/search` por pergunta nova; não são geradas pesquisas alternativas nem há paginação automática.
- Saída de fontes limitada a **50**. O OpenRouter recebe apenas as 12 primeiras fontes para reduzir o contexto enviado ao modelo.
- A chamada a `/images` só acontece quando o utilizador abre a tab **Imagens**; a saída é limitada a **100 imagens**.
- Resultados de texto ficam em cache D1 por 12 horas; pedidos com termos recentes (por exemplo, hoje/agora/últimas notícias) usam cache de 1 hora. Imagens ficam em cache por 24 horas.
- Perguntas repetidas com o mesmo texto normalizado reutilizam o cache. Saudações, confirmações e tarefas de tradução, reformulação ou continuação não disparam uma nova pesquisa.
- A tabela `ai_search_cache` foi criada na D1 de produção. A extensão também contém o SQL para novas instalações.

## Regras de publicação e interação

- As contas normais (`author`) não podem criar artigos através de `/api/v1/posts`.
- Só a chave/sessão administrativa pode publicar, editar/gerir e eliminar artigos através do painel administrativo.
- Todas as contas de utilizador podem ler o feed, gostar e comentar. Rotas normais de criar, editar, eliminar, votar, seguir e republicar estão bloqueadas.
- O app não inclui compositor, analytics de criador nem ecrã de publicações próprias.
- A monetização é uma autorização por conta e um registo interno; não é integração de pagamentos nem promessa de pagamento automático.

## Notificações

As notificações são mensagens persistentes numa caixa de entrada com assunto, remetente, categoria, data e estado de leitura. O utilizador pode abrir a mensagem e marcar como lida. **Isto não envia emails SMTP nem notificações push Android**; esses canais exigem serviços de entrega adicionais.

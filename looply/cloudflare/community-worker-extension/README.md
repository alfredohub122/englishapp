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
- `POST /api/v1/ai/search`: chama o OpenRouter em todas as perguntas. Só chama Serper quando o utilizador ativa explicitamente **Internet** no compositor. Nessa ação faz no máximo uma consulta textual e uma consulta de imagens em paralelo, devolve até 50 fontes e 100 imagens, e envia apenas as 12 primeiras fontes ao OpenRouter. Guarda a conversa e as mensagens em D1.
- `PUT /api/v1/me/data/app-backup` e `GET /api/v1/me/data/app-backup`: sincronização do histórico, separadores, miniaturas comprimidas, favoritos, atividades e metadados de downloads da conta Google. O servidor rejeita preferências da aplicação e o pacote não inclui conversas IA nem sessões/cookies nativos do WebView. Limite de 1,5 MB por backup.

## Secrets do Worker

- `OPENROUTER_API_KEY`: já está configurada como secret no Worker. O endpoint seleciona `openrouter/free`, não um modelo pago.
- `SERPER_API_KEY`: configurada como secret no Worker de produção. Não coloques o token no código, no APK ou neste repositório.

## Limites e poupança de créditos Serper

- A pesquisa Serper fica completamente desligada por omissão. O chat normal usa somente OpenRouter.
- Quando a pessoa ativa **Internet** antes de enviar a pergunta, há no máximo uma chamada `/search` e uma chamada `/images`, em paralelo e sem pesquisas alternativas nem paginação.
- Saída limitada a **50 fontes** e **100 imagens**. O OpenRouter recebe apenas as 12 primeiras fontes para reduzir o contexto.
- Resultados de texto ficam em cache D1 por 12 horas; imagens por 24 horas. Pesquisas repetidas com o mesmo texto normalizado não gastam novos créditos dentro do período de cache.
- Saudações, perguntas normais e tarefas de tradução/reformulação não chamam Serper enquanto **Internet** estiver desligado.
- A tabela `ai_search_cache` foi criada na D1 de produção. A extensão também contém o SQL para novas instalações.

## Regras de publicação e interação

- As contas normais (`author`) não podem criar artigos através de `/api/v1/posts`.
- Só a chave/sessão administrativa pode publicar, editar/gerir e eliminar artigos através do painel administrativo.
- Todas as contas de utilizador podem ler o feed, gostar e comentar. Rotas normais de criar, editar, eliminar, votar, seguir e republicar estão bloqueadas.
- O app não inclui compositor, analytics de criador nem ecrã de publicações próprias.
- A monetização é uma autorização por conta e um registo interno; não é integração de pagamentos nem promessa de pagamento automático.

## Notificações

As notificações são mensagens persistentes numa caixa de entrada com assunto, remetente, categoria, data e estado de leitura. O utilizador pode abrir a mensagem e marcar como lida. **Isto não envia emails SMTP nem notificações push Android**; esses canais exigem serviços de entrega adicionais.

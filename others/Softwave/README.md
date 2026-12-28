Atualize o meu snackbar para ser perfeitamente como este mas sem a cor roxa mas sim branco ou preto cinza dependendo do tema algo perfeito e tem que estar no bottom

<!DOCTYPE html>
<html lang="pt">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Exemplo de Snackbar</title>
  <style>
    body {
      font-family: Arial, sans-serif;
      display: flex;
      justify-content: center;
      align-items: center;
      height: 100vh;
      margin: 0;
      background-color: #f4f4f9;
    }

    button.trigger-btn {
      padding: 12px 24px;
      font-size: 16px;
      cursor: pointer;
      background-color: #007bff;
      color: white;
      border: none;
      border-radius: 6px;
    }

    button.trigger-btn:hover {
      background-color: #0056b3;
    }

    /* Estilo base do Snackbar */
    #snackbar {
      visibility: hidden;
      min-width: 280px;
      background-color: #323232;
      color: #fff;
      border-radius: 6px;
      padding: 14px 20px;
      position: fixed;
      z-index: 1000;
      left: 50%;
      bottom: 30px;
      transform: translateX(-50%);
      font-size: 15px;
      box-shadow: 0 4px 12px rgba(0, 0, 0, 0.25);
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 16px;
      opacity: 0;
      transition: opacity 0.3s ease, bottom 0.3s ease;
    }

    /* Classe aplicada para mostrar o Snackbar */
    #snackbar.show {
      visibility: visible;
      opacity: 1;
      bottom: 40px;
    }

    /* Botão de ação opcional dentro do Snackbar */
    #snackbar .action-btn {
      background: none;
      border: none;
      color: #bb86fc;
      font-weight: bold;
      cursor: pointer;
      text-transform: uppercase;
      font-size: 13px;
      padding: 0;
    }

    #snackbar .action-btn:hover {
      text-decoration: underline;
    }
  </style>
</head>
<body>

  <button class="trigger-btn" onclick="mostrarSnackbar('Item guardado com sucesso!')">
    Mostrar Snackbar
  </button>

  <!-- Elemento Snackbar -->
  <div id="snackbar">
    <span id="snackbar-message">Mensagem aqui</span>
    <button class="action-btn" onclick="fecharSnackbar()">Desfazer</button>
  </div>

  <script>
    let snackbarTimeout;

    function mostrarSnackbar(mensagem, duracao = 3000) {
      const snackbar = document.getElementById("snackbar");
      const messageEl = document.getElementById("snackbar-message");

      messageEl.textContent = mensagem;
      snackbar.classList.add("show");

      // Reinicia o temporizador caso já esteja visível
      clearTimeout(snackbarTimeout);
      snackbarTimeout = setTimeout(() => {
        fecharSnackbar();
      }, duracao);
    }

    function fecharSnackbar() {
      const snackbar = document.getElementById("snackbar");
      snackbar.classList.remove("show");
      clearTimeout(snackbarTimeout);
    }
  </script>

</body>
</html>


Também quero que na tela de tools nas aba tools tenha uma nova funcionalidade que é, editor de documentos ( que tem que abrir uma tela em HTML e carregar o editor web mas tudo parecendo nativo porque ele tem que se comunicar com o APP perfeitamente sem falhas... E também tem que haver editor de planilhas e conversor de extensões de documentos imagens para PDF
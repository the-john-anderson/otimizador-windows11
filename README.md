# Win11 Celeron Study

Deixa o **Windows 11 leve e funcional para estudar** em computadores fracos (por exemplo, Intel Celeron com 4 GB de RAM): remove o que pesa e distrai, desliga telemetria e propaganda, deixa o Microsoft Edge minimalista e atualiza o sistema. Tudo com ferramentas nativas do Windows e com backup para desfazer.

> **Leia antes de rodar.** O script altera o sistema inteiro, remove apps, atualiza o Windows e **reinicia o PC**. Use em um computador seu (ou com autorização do dono) e salve seus arquivos antes.

## Requisitos

- Windows 11 (Home ou Pro), com uma conta de administrador.
- Internet (o script baixa o Win11Debloat, roda o `winget` e o Windows Update).
- Pelo menos 8 GB livres no disco e o notebook **ligado na tomada**.
- PowerShell sem modo restrito (veja [Solução de problemas](#solução-de-problemas)).

## Instalação com um comando

Abra o **Terminal** ou o **Windows PowerShell** (não precisa ser como administrador) e cole:

```powershell
irm https://raw.githubusercontent.com/the-john-anderson/otimizador-windows11/main/install.ps1 | iex
```

O instalador mostra um resumo do que será feito e pede confirmação. Depois pede permissão de administrador (UAC), baixa o script, **confere o SHA-256** e executa. Ao final, o PC reinicia sozinho em 30 segundos.

### Com opções

Com `irm | iex` não dá para passar parâmetros. Para usar opções, escreva assim:

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/the-john-anderson/otimizador-windows11/main/install.ps1))) -Yes -NoReboot
```

| Opção | O que faz |
|---|---|
| `-Yes` | Não pede confirmação (automação). |
| `-NoReboot` | Não reinicia ao final; reinicie você mesmo depois. |
| `-NonInteractive` | Nunca pausa o console (exige `-Yes`). |
| `-DownloadOnly` | Só baixa e confere o script na pasta atual, sem executar nada. |

### Versão fixa (recomendado)

O endereço com `main` entrega sempre a **última versão publicada**. Para travar em uma versão específica e revisada, use a tag no endereço:

```powershell
irm https://raw.githubusercontent.com/the-john-anderson/otimizador-windows11/v1.0.0/install.ps1 | iex
```

### Mais seguro: baixar, ler e só então executar

`irm | iex` executa código da internet como administrador. Se preferir revisar antes:

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/the-john-anderson/otimizador-windows11/main/install.ps1))) -DownloadOnly
# leia o Invoke-Win11CeleronStudy.ps1 baixado na pasta atual e, se concordar:
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Invoke-Win11CeleronStudy.ps1
```

Também funciona baixar o repositório (botão **Code > Download ZIP**) e dar duplo clique em `Executar-Otimizacao.cmd`.

## O que o script faz

| Etapa | Ação |
|---|---|
| 1 | Cria um ponto de restauração. |
| 2 | Remove apps pré-instalados desnecessários (Xbox, Copilot, Teams, Clima, Notícias, Clipchamp, jogos etc.) e remove o OneDrive quando é seguro. |
| 3 | Desliga telemetria, anúncios, sugestões, IA (Copilot, Recall, Click to Do) e localização; limpa a tela de bloqueio (sem fotos rotativas, sem clima e sem widgets); remove o ícone de Multitarefa da barra. |
| 4 | Edge minimalista: Nova Guia sem foto, atalhos e feed; sem barra lateral, Copilot e "pesquisas populares"; bloqueio de anúncios com uBlock Origin Lite; DNS criptografado (Cloudflare Security). |
| 5 | Desativa serviços, tarefas agendadas e apps de inicialização que não fazem falta. |
| 6 | Ajusta energia, efeitos visuais, memória, NTFS e as verificações do Defender para um PC fraco. |
| 7 | Complementa com o [Win11Debloat](https://github.com/Raphire/Win11Debloat) (versão e hash fixos, licença MIT). |
| 8 | Atualiza os aplicativos (`winget upgrade --all`) e o Windows (Windows Update nativo). |
| 9 | Limpa componentes antigos (DISM), gera o script de desfazer e reinicia. |

**Não é mexido:** Windows Defender, Windows Update, Loja, Calculadora, Fotos, Bloco de Notas, Paint, Ferramenta de Captura, Gravador de Voz, Media Player, câmera, microfone, áudio, Bluetooth, impressão e a conta Microsoft/Office. O Windows **não** passa a usar o CompactOS (pesaria no processador).

**Efeitos que você vai notar:**

- Notificações do Windows desligadas (religue em Configurações > Sistema > Notificações). O Defender continua protegendo, mas sem avisar: confira o histórico de proteção de vez em quando.
- Localização desligada: o fuso horário automático deixa de funcionar.
- Busca do Windows desativada (o Menu Iniciar continua abrindo normalmente).

## Depois da execução: o trabalho só termina no segundo boot

Se o Windows Update deixar uma reinicialização pendente (comum), o script **não** consegue fazer a limpeza final antes de reiniciar. Ele agenda uma tarefa única que roda sozinha no próximo boot, como SYSTEM: reaplica o ajuste da busca, executa a limpeza do DISM (libera vários GB) e se apaga. **Depois do reinício, deixe o PC ligado por 15 a 30 minutos.** O andamento fica em `C:\ProgramData\Win11CeleronStudy\backup-*\pos-update.log`.

## Como desfazer

- **Script de desfazer:** na pasta `C:\ProgramData\Win11CeleronStudy\backup-<data>\`, clique com o botão direito em `Desfazer-Otimizacao.ps1` > **Executar com o PowerShell**, ou rode no PowerShell:
  ```powershell
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\ProgramData\Win11CeleronStudy\backup-<data>\Desfazer-Otimizacao.ps1"
  ```
  Restaura registro, serviços, tarefas, energia e componentes desativados (inclusive com a política de execução padrão do Windows).
- **Ponto de restauração:** Painel de Controle > Recuperação > Abrir Restauração do Sistema. É a única forma de desfazer o que o Win11Debloat alterou.
- **Apps removidos:** a lista fica em `apps-removidos.txt` na mesma pasta; reinstale pela Microsoft Store.
- O log completo de cada execução fica em `log.txt` nessa pasta.

## Solução de problemas

| Sintoma | O que fazer |
|---|---|
| "O PowerShell está em modo restrito" | O **Controle Inteligente de Aplicativos** (Smart App Control) ou um **App Control** está ativo. Nada foi alterado. Em Segurança do Windows > Controle de aplicativos e navegador, dá para desligar o Controle Inteligente (em versões antigas do Windows 11 ele **não podia ser religado sem reinstalar o sistema**: decida com calma). Em PCs da escola ou do trabalho, é política do administrador e você não deve contorná-la. |
| "Permissão de administrador (UAC) cancelada" | Rode de novo e aceite o aviso. Sem administrador nada é alterado. |
| "Não foi possível baixar..." | Sem internet, proxy ou firewall bloqueando `raw.githubusercontent.com`. Confira a conexão e tente de novo. |
| "SHA-256 diferente do esperado" | O arquivo baixado não é o que foi publicado (download corrompido ou alterado). **Nada foi executado.** Tente de novo; se persistir, não use e abra uma issue. |
| "Este instalador ainda não foi configurado" | Você está em um fork que ainda não rodou `tools/Update-Pin.ps1` (veja [Para mantenedores](#para-mantenedores)). |
| Antivírus bloqueou o script | Scripts que mudam o sistema inteiro costumam alertar. Leia o código (`-DownloadOnly`) e, se concordar, libere. |
| Quero só a parte offline | A remoção de apps, privacidade, Edge, serviços e desempenho rodam sem internet; só o Win11Debloat, o `winget` e o Windows Update precisam dela e são pulados com aviso. |

## Segurança

- O instalador baixa o script de uma **tag fixa** e só o executa se o **SHA-256** bater com o valor gravado no próprio `install.ps1`. O download vai para uma pasta com nome aleatório que só administradores escrevem (ninguém troca o arquivo entre a conferência e a execução). O Win11Debloat também é baixado com versão e hash fixos.
- Isso protege contra download corrompido e contra troca do arquivo no caminho. **Não** protege contra alguém que controle este repositório (ele poderia mudar o instalador e o hash juntos) nem contra tags movidas. Por isso: leia o código, prefira uma versão fixa e confie apenas em repositórios que você conhece.
- O script **não** coleta nem envia dados seus. As únicas conexões são para baixar o Win11Debloat (GitHub), os pacotes do `winget`, as atualizações do Windows e a extensão uBlock Origin Lite (pela loja do Edge). O Edge passa a resolver nomes pelo DNS da Cloudflare.

## Para mantenedores

O `install.ps1` só executa o script cujo SHA-256 está gravado nele. A cada mudança no `Invoke-Win11CeleronStudy.ps1`, publique uma nova versão:

No Windows (PowerShell):

```powershell
.\tools\Update-Pin.ps1 -Tag v1.1.0 -Repo usuario/repositorio   # -Repo só na primeira vez
```

No Linux ou macOS (Python 3):

```bash
python3 tools/update_pin.py --tag v1.1.0 --repo usuario/repositorio   # --repo só na primeira vez
```

Depois, faça o commit e publique a tag:

```bash
git add -A
git commit -m "release: v1.1.0"
git tag -a v1.1.0 -m "v1.1.0"
git push origin main --follow-tags
```

- O `Update-Pin.ps1` / `update_pin.py` grava repositório, tag e hash no `install.ps1` e acerta os endereços deste README.
- A tag precisa estar no **mesmo commit** do `install.ps1` atualizado e ser enviada ao GitHub (`--follow-tags`).
- `Invoke-Win11CeleronStudy.ps1` deve continuar em **UTF-8 com BOM e CRLF**, e o `.gitattributes` o mantém sem conversão (`-text`) para que o GitHub sirva exatamente os bytes que foram hasheados. O `install.ps1` é **UTF-8 sem BOM** de propósito (com BOM, `irm | iex` falha no Windows PowerShell 5.1).

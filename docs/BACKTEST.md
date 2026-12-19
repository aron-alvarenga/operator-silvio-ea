# Guia de backtest no MetaTrader 5

Este guia explica, passo a passo, como testar o **OperatorSilvio EA** no Testador de Estratégia do MetaTrader 5 e como ler os resultados. Ele também descreve a bateria de testes comparativos dos filtros do Pivot Boss (issue #3).

> Os nomes de menus e campos podem variar um pouco conforme a versão e o idioma do MT5. Quando útil, o nome em inglês aparece entre parênteses.

---

## Sumário

1. [Instalar e compilar o EA](#1-instalar-e-compilar-o-ea)
2. [Abrir o Testador de Estratégia](#2-abrir-o-testador-de-estratégia)
3. [Aba Configurações](#3-aba-configurações)
4. [Aba Parâmetros](#4-aba-parâmetros)
5. [Rodar o teste](#5-rodar-o-teste)
6. [Ler os resultados](#6-ler-os-resultados)
7. [Salvar o relatório](#7-salvar-o-relatório)
8. [Bateria comparativa dos filtros do Pivot Boss](#8-bateria-comparativa-dos-filtros-do-pivot-boss)
9. [Cuidados importantes](#9-cuidados-importantes)
10. [Problemas comuns](#10-problemas-comuns)

---

## 1. Instalar e compilar o EA

1. No MT5, abra **Arquivo → Abrir Pasta de Dados**.
2. Copie `OperatorSilvioEA.mq5` para a pasta `MQL5\Experts\`.
3. Abra o arquivo no **MetaEditor** (tecla **F4** no MT5) e compile com **F7**.
4. Confira a aba **Erros** do MetaEditor: precisa aparecer **0 errors**.
5. Volte ao MT5, abra o **Navegador** (Ctrl+N), clique com o botão direito em **Consultor expert** (Expert Advisors) e escolha **Atualizar**.
6. O EA aparece **direto em "Consultor expert"**, abaixo das subpastas (Advisors, Examples, Free Robots etc.). Role a lista até o fim para vê-lo.

> Confira se o arquivo foi copiado para a pasta certa: depois de compilar, `MQL5\Experts\` precisa conter `OperatorSilvioEA.mq5` **e** `OperatorSilvioEA.ex5`. Se o `.ex5` não existir, o EA não aparece no Navegador nem no testador.

> **Importante:** o testador usa o arquivo compilado (`.ex5`), não o `.mq5`. Sempre que o código mudar (por exemplo, depois de um `git pull`), copie o arquivo de novo e recompile antes de testar.

---

## 2. Abrir o Testador de Estratégia

Pressione **Ctrl+R** ou use o menu **Exibir → Testador de Estratégia**.

O painel abre na parte de baixo da janela com as abas:

| Aba | Para que serve |
|---|---|
| **Configurações** | Escolher EA, símbolo, período, datas e modo de simulação |
| **Parâmetros** | Definir os inputs do EA |
| **Backtest** | Relatório com as estatísticas do teste |
| **Gráfico** | Curva de saldo e de capital |
| **Diário** | Mensagens do EA e do testador |

---

## 3. Aba Configurações

| Campo | O que colocar | Por quê |
|---|---|---|
| **Expert** | `OperatorSilvioEA.ex5` | O EA que será testado |
| **Símbolo** | `EURUSD` (depois repita com `GBPUSD`) | Pares sugeridos para a estratégia |
| **Período** | `M15` | Timeframe padrão da estratégia (`InpTF`) |
| **Data** | "Período personalizado", com pelo menos 2 anos (ex.: 01/12/2024 a 01/12/2026) | Amostra grande o bastante para conter mercados laterais e de tendência |
| **Para frente** (Forward) | **1/4** | O MT5 reserva os últimos 25% do período como teste **fora da amostra** e mostra o resultado separado |
| **Atrasos** (Delays) | "Atraso aleatório" ou um valor fixo, como 100 ms | Simula a demora entre o sinal e a execução real |
| **Modelagem** (Modelling) | **Cada tick baseado em ticks reais** (Every tick based on real ticks) | Usa os ticks e o spread reais da corretora; é o modo mais fiel |
| **Depósito** | Ex.: 10.000 USD | Saldo inicial da simulação |
| **Alavancagem** | A mesma da sua conta (ex.: 1:100) | Afeta o cálculo de margem |
| **Otimização** | **Desativada** | Aqui o objetivo é testar configurações fixas, não procurar parâmetros |

### Sobre os modos de modelagem

| Modo | Fidelidade | Velocidade | Quando usar |
|---|---|---|---|
| Cada tick baseado em ticks reais | Alta | Lenta | **Resultado final e comparações** |
| Cada tick | Média (ticks gerados artificialmente) | Média | Testes rápidos intermediários |
| OHLC em M1 | Baixa | Rápida | Só para checar se o EA roda |
| Somente preços de abertura | Muito baixa | Muito rápida | Não recomendado para este EA (o breakeven atua tick a tick) |

> Na primeira execução com ticks reais, o MT5 baixa o histórico de ticks da corretora. Isso pode demorar bastante; as execuções seguintes são muito mais rápidas.

---

## 4. Aba Parâmetros

Aqui ficam todos os inputs do EA, agrupados como no código (Geral, Tendência, Swing/Fibonacci, Pivot Boss, Risco/Saídas, Proteções).

### Salvar e carregar configurações

Para não redigitar os parâmetros a cada teste:

1. Ajuste os valores desejados.
2. Clique com o botão direito na tabela de parâmetros → **Salvar**.
3. Dê um nome descritivo, como `cenario_A.set`.
4. Nos próximos testes, use botão direito → **Carregar**.

### Recomendações

- Deixe `InpVerbose = true` para ver no Diário cada sinal e cada ordem.
- Altere **apenas** os parâmetros que você quer comparar. Mudar vários ao mesmo tempo impede saber qual deles causou a diferença.

---

## 5. Rodar o teste

1. Clique em **Iniciar**.
2. Acompanhe a barra de progresso na parte de baixo.
3. Deixe o **Modo visual** desmarcado para testes completos. Ele abre um gráfico animado, candle a candle, e é muito mais lento; use-o apenas para investigar uma operação específica.

---

## 6. Ler os resultados

### Aba Backtest

| Métrica | O que significa | Como interpretar |
|---|---|---|
| **Lucro líquido total** (Total Net Profit) | Resultado final em dinheiro | Nunca decida só por ele |
| **Fator de lucro** (Profit Factor) | Lucro bruto ÷ prejuízo bruto | Abaixo de 1,0 perde dinheiro; acima de 1,3 é razoável |
| **Payoff esperado** (Expected Payoff) | Resultado médio por operação | Precisa cobrir com folga spread e comissão |
| **Rebaixamento máximo do capital** (Equity Drawdown Maximal) | Maior queda do pico ao fundo, em valor e em % | Quanto menor, melhor. Pergunte-se se você aguentaria essa queda na conta real |
| **Total de negociações** (Total Trades) | Quantidade de operações | Menos de ~100 operações dá pouca confiança estatística |
| **Máximo de perdas consecutivas** (Maximum consecutive losses) | Maior sequência de perdas seguidas | Indica o quanto o sistema é difícil de seguir psicologicamente |
| **Fator de recuperação** (Recovery Factor) | Lucro líquido ÷ drawdown máximo | Quanto maior, melhor |
| **Índice de Sharpe** (Sharpe Ratio) | Retorno em relação à variação dos resultados | Útil para comparar cenários entre si |
| **Qualidade do histórico** (History Quality) | Percentual de dados reais usados | O ideal é perto de 100%. Se estiver baixo, desconfie do resultado |

### Resultado fora da amostra (Forward)

Com **Para frente = 1/4**, o MT5 mostra dois conjuntos de resultados:

- **Backtest:** período dentro da amostra (os primeiros 75%).
- **Forward:** período fora da amostra (os últimos 25%).

Um cenário que vai bem dentro da amostra e mal fora dela provavelmente está **ajustado ao passado** (overfitting) e tende a decepcionar em conta real.

### Aba Gráfico

Mostra a curva de saldo (azul) e de capital (verde).

- **Bom sinal:** curva subindo de forma relativamente constante.
- **Mau sinal:** lucro concentrado em poucos saltos, ou longos períodos de lado ou em queda.

### Aba Diário: resumo de sinais descartados

Ao final de cada backtest, o EA imprime no Diário um resumo com prefixo `[PFT]`:

```
[PFT] ===== Resumo de sinais (EURUSD PERIOD_M15) =====
[PFT] Barras novas avaliadas                     35000
[PFT] Ja havia posicao aberta                     1200
[PFT] Bloqueado por protecoes                    14000
[PFT] Sem tendencia (EMAs)                       12000
[PFT] Recuo nao chegou (InpFibMin)                3100
[PFT] Contra o vies do CPR (InpUsePivotBias)        85
[PFT] Sem confluencia (InpUseConfluence)            40
[PFT] SL acima do maximo (InpMaxSLATR)              12
[PFT] Ordens enviadas                              180
...
```

Os números acima são apenas ilustrativos.

Como ler:

- Os filtros são avaliados **em sequência**. Cada sinal é contado só no **primeiro** filtro que o barrou. Um sinal sem tendência, por exemplo, nunca chega ao filtro de confluência.
- **Ordens enviadas** deve bater com o total de operações do relatório.
- O resumo aparece mesmo com `InpVerbose = false`.

> Dica: clique com o botão direito no Diário → **Abrir** para ver o arquivo de log completo, útil quando o teste gera muitas mensagens.

---

## 7. Salvar o relatório

1. Na aba **Backtest**, clique com o botão direito → **Relatório** → **HTML** (ou XML, para abrir no Excel).
2. Use um nome que identifique o teste, como `EURUSD_M15_cenario_A.html`.
3. Copie também o resumo `[PFT]` do Diário.

---

## 8. Bateria comparativa dos filtros do Pivot Boss

Objetivo: medir o impacto de cada filtro do Pivot Boss e escolher a configuração padrão recomendada (issue #3).

### Configuração comum a todos os testes

- Pares: **EURUSD** e **GBPUSD**
- Período do gráfico: **M15**
- Datas: **2 anos**, com **Para frente = 1/4**
- Modelagem: **Cada tick baseado em ticks reais**
- Demais parâmetros: **valores padrão**

### Cenários

| Cenário | `InpUsePivotBias` | `InpUseCPRWidth` | `InpUseConfluence` | O que mede |
|---|---|---|---|---|
| **0** (base) | false | false | false | Estratégia sem nenhum filtro de pivô |
| **A** (padrão atual) | true | false | false | Efeito do viés do CPR |
| **B** | true | true | false | Viés + CPR estreito |
| **C** | true | false | true | Viés + confluência Fibonacci × pivô |
| **D** | true | true | true | Todos os filtros juntos |

São 5 cenários × 2 pares = **10 backtests**. Salve um arquivo `.set` para cada cenário.

### Tabela de resultados

Preencha uma linha por par e cenário:

| Par | Cenário | PF (dentro) | PF (fora) | DD máx (%) | Operações | Perdas seguidas | Filtro que mais descartou |
|---|---|---|---|---|---|---|---|
| EURUSD | 0 | | | | | | |
| EURUSD | A | | | | | | |
| EURUSD | B | | | | | | |
| EURUSD | C | | | | | | |
| EURUSD | D | | | | | | |
| GBPUSD | 0 | | | | | | |
| GBPUSD | A | | | | | | |
| GBPUSD | B | | | | | | |
| GBPUSD | C | | | | | | |
| GBPUSD | D | | | | | | |

### Como escolher a configuração recomendada

1. **Descarte** cenários com fator de lucro abaixo de 1,0 fora da amostra.
2. **Descarte** cenários com poucas operações (menos de ~100 no total), pois o resultado não é confiável.
3. Entre os restantes, prefira o que tem **melhor relação entre fator de lucro e drawdown** e **resultado consistente nos dois pares**.
4. Compare sempre com o **cenário 0**: se um filtro não melhora o resultado em relação à base, ele só reduz o número de operações.
5. Registre a tabela e a conclusão nos comentários da issue #3.

---

## 9. Cuidados importantes

- **Overfitting:** escolha a configuração pelo resultado dentro da amostra e use o período fora da amostra só para **confirmar**. Se você ajustar parâmetros olhando para o período fora da amostra, ele deixa de ser um teste independente.
- **Poucos parâmetros por vez:** otimizar muitos parâmetros juntos tende a ajustar o EA ao passado.
- **Custos:** confira se a corretora aplica comissão no testador. Algumas só cobram na conta real; nesse caso, o resultado real será pior que o do backtest.
- **Horário do servidor:** `InpStartHour` e `InpEndHour` usam a hora do servidor da corretora. Confirme que a janela configurada cobre as sessões de Londres e Nova York.
- **Pivôs diários:** os níveis do Pivot Boss usam o candle D1 da corretora. O horário de fechamento do dia varia entre corretoras e pode deslocar os níveis, então resultados de corretoras diferentes não são diretamente comparáveis.
- **Depois do backtest:** rode a configuração escolhida em **conta demo** por algumas semanas antes de usar dinheiro real, sempre com risco baixo (`InpRiskPct`).

---

## 10. Problemas comuns

| Sintoma | Causa provável | O que fazer |
|---|---|---|
| EA não aparece no Navegador nem no testador | Arquivo fora de `MQL5\Experts\`, não compilado (sem `.ex5`) ou Navegador desatualizado | Confira a pasta pelo menu **Arquivo → Abrir Pasta de Dados**, compile com F7, atualize o Navegador e role até o fim de "Consultor expert" |
| Teste termina na hora com "parâmetros incorretos" | Input inválido (ex.: `InpFibMin >= InpFibMax`, `InpConfFibMin >= InpConfFibMax`) | Veja a mensagem no Diário e corrija o parâmetro |
| Nenhuma operação | Filtros muito restritivos, horário fora da sessão ou spread acima de `InpMaxSpreadPts` | Consulte o resumo `[PFT]` no Diário para ver qual filtro está barrando |
| Teste muito lento | Ticks reais em período longo, ou modo visual ligado | Desligue o modo visual; para testes exploratórios use "OHLC em M1" e confirme depois com ticks reais |
| Qualidade do histórico baixa | Corretora sem ticks reais para o período | Use um período mais recente ou outra corretora |
| Resultado muda entre execuções | "Atraso aleatório" ligado | Normal; para comparações exatas use um atraso fixo |

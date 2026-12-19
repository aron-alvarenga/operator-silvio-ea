# OperatorSilvio EA

Expert Advisor para **MetaTrader 5** (MQL5), voltado a **forex em timeframes intradiários** (abaixo de D1). Opera **pullbacks a favor da tendência**, combinando EMAs, Fibonacci e Pivot Boss (CPR e Camarilla).

> **Uso pessoal.** Não é um produto comercial e não oferece garantia de resultado. Operar no mercado financeiro envolve risco de perda. Teste em backtest e em conta demo antes de usar dinheiro real.

---

## Como a estratégia funciona

A cada candle novo, o EA analisa o último candle **fechado** e só abre operação se todas as condições abaixo forem atendidas.

### 1. Tendência (EMAs)
| Direção | Condição |
|---|---|
| Compra | EMA 8 > EMA 25 > EMA 100 > EMA 200 e fechamento acima da EMA 200 |
| Venda | EMA 8 < EMA 25 < EMA 100 < EMA 200 e fechamento abaixo da EMA 200 |

### 2. Perna de impulso (swing)
- O EA identifica o último topo e fundo confirmados (padrão de fractal, com `InpSwingStrength` barras de cada lado).
- A perna vai do swing oposto anterior até o swing mais recente.
- A perna precisa ter pelo menos `InpMinLegATR` x ATR (padrão 2,0) e ter terminado há no máximo `InpMaxBarsSinceLeg` barras.
- A perna precisa estar na mesma direção da tendência.
- Cada perna é operada **uma única vez**.

### 3. Fibonacci
- O preço precisa ter recuado **pelo menos 38,2%** da perna (`InpFibMin`) e **no máximo 78,6%** (`InpFibMax`). Recuo mais profundo invalida o setup.
- O toque na zona precisa ter ocorrido nas últimas `InpPullbackBars` barras (padrão 3).

### 4. Pivot Boss (CPR e Camarilla)
Os níveis são calculados a partir do candle D1 anterior:

- **CPR:** `P = (H+L+C)/3`, `BC = (H+L)/2`, `TC = 2P − BC`
- **Camarilla:** `H3/L3 = C ± range × 1,1/4`, `H4/L4 = C ± range × 1,1/2`

Uso no EA:
- **Viés (ligado por padrão):** compra só com fechamento acima do topo do CPR, venda só abaixo da base do CPR.
- **Largura do CPR (desligado por padrão):** só opera se o CPR for estreito em relação ao range do dia anterior. No Pivot Boss, CPR estreito sugere dia de tendência.
- **Confluência (desligada por padrão):** exige que a zona de Fibonacci da confluência (`InpConfFibMin` a `InpConfFibMax`, padrão 38,2% a 61,8%) coincida com algum nível de pivô (P, TC, BC, H3, L3, H4, L4), com tolerância de `InpConfluenceATR` x ATR. Essa faixa é independente da faixa de entrada (`InpFibMin`/`InpFibMax`) e, por padrão, mais estreita que ela.

### 5. Gatilho de entrada
- **Compra:** candle fechado de alta, com fechamento acima da EMA 8.
- **Venda:** candle fechado de baixa, com fechamento abaixo da EMA 8.
- A entrada é a mercado, na abertura do candle seguinte.

### 6. Saídas
- **Stop Loss:** além do extremo do recuo, com folga de `InpSLBufferATR` x ATR. Limitado entre `InpMinSLATR` e `InpMaxSLATR` x ATR. Se o SL estrutural passar do máximo, a operação é ignorada.
- **Take Profit:** `InpRR` x a distância do SL (padrão 1,5).
- SL e TP são **sempre enviados junto com a ordem**.
- **Breakeven (opcional):** quando o preço percorre `InpBEPctOfTP`% do caminho até o TP, o SL vai para o preço de entrada mais uma pequena folga. A modificação só é enviada se respeitar o stops level e o freeze level da corretora (em relação ao SL atual, ao TP atual e ao novo SL). Se for recusada, o EA espera `InpBERetrySecs` segundos antes de tentar de novo.

---

## Proteções

| Proteção | Parâmetro | Padrão |
|---|---|---|
| Risco por operação (% do saldo) | `InpRiskPct` | 0,5 |
| Perda diária máxima (% do saldo) | `InpMaxDailyLossPct` | 2,0 |
| Máximo de operações por dia | `InpMaxTradesDay` | 3 |
| Spread máximo (pontos) | `InpMaxSpreadPts` | 30 |
| Horário de operação (hora do servidor) | `InpStartHour` / `InpEndHour` | 9 / 19 |
| Sem novas entradas na sexta após | `InpFridayStopHour` | 18 |
| Posições simultâneas | fixo | 1 por símbolo/magic |

O tamanho do lote é calculado automaticamente a partir do risco e da distância do SL. Se o lote calculado ficar abaixo do mínimo da corretora, a operação é ignorada, para não arriscar mais do que o configurado. Também há verificação de margem livre.

---

## Instalação

1. No MT5, abra **Arquivo > Abrir Pasta de Dados**.
2. Copie o arquivo `.mq5` para `MQL5/Experts/`.
3. Abra o arquivo no **MetaEditor** (F4) e compile com **F7**. Não deve haver erros.
4. No MT5, atualize o Navegador (clique direito > Atualizar) e arraste o EA para o gráfico.
5. Ative o **Algo Trading** na barra superior e marque "Permitir negociação algorítmica" nas propriedades do EA.

---

## Parâmetros

### Geral
| Parâmetro | Padrão | Descrição |
|---|---|---|
| `InpMagic` | 20261218 | Identificador das ordens do EA. Use um valor diferente por instância |
| `InpTF` | M15 | Timeframe de operação (precisa ser menor que D1) |
| `InpComment` | PFT | Comentário nas ordens |
| `InpVerbose` | true | Escreve logs na aba Experts |

### Tendência
| Parâmetro | Padrão |
|---|---|
| `InpEMA1` / `InpEMA2` / `InpEMA3` / `InpEMA4` | 8 / 25 / 100 / 200 |
| `InpATRPeriod` | 14 |

### Swing e Fibonacci
| Parâmetro | Padrão | Descrição |
|---|---|---|
| `InpSwingStrength` | 3 | Barras de cada lado para confirmar um swing |
| `InpLookback` | 120 | Barras analisadas para achar swings |
| `InpMaxBarsSinceLeg` | 30 | Idade máxima do fim da perna |
| `InpMinLegATR` | 2,0 | Tamanho mínimo da perna (x ATR) |
| `InpFibMin` / `InpFibMax` | 0,382 / 0,786 | Faixa de recuo aceita |
| `InpPullbackBars` | 3 | Janela para o toque na zona |

### Pivot Boss
| Parâmetro | Padrão | Descrição |
|---|---|---|
| `InpUsePivotBias` | true | Viés pelo CPR |
| `InpUseCPRWidth` | false | Filtro de CPR estreito |
| `InpMaxCPRWidth` | 0,35 | Largura máxima do CPR (fração do range de ontem) |
| `InpUseConfluence` | false | Exige confluência Fibonacci x pivô |
| `InpConfluenceATR` | 0,3 | Tolerância da confluência (x ATR) |
| `InpConfFibMin` / `InpConfFibMax` | 0,382 / 0,618 | Faixa de recuo usada na confluência (precisa ficar entre 0 e 1, com mínimo < máximo) |

### Risco e saídas
| Parâmetro | Padrão |
|---|---|
| `InpRiskPct` | 0,5 |
| `InpSLBufferATR` | 0,2 |
| `InpMinSLATR` / `InpMaxSLATR` | 0,8 / 3,0 |
| `InpRR` | 1,5 |
| `InpUseBE` | true |
| `InpBEPctOfTP` | 60 |
| `InpBEOffsetPts` | 10 |
| `InpBERetrySecs` | 10 |

### Proteções
| Parâmetro | Padrão |
|---|---|
| `InpMaxDailyLossPct` | 2,0 |
| `InpMaxTradesDay` | 3 |
| `InpMaxSpreadPts` | 30 |
| `InpSlippagePts` | 20 |
| `InpUseSession` | true |
| `InpStartHour` / `InpEndHour` | 9 / 19 |
| `InpFridayStopHour` | 18 |

---

## Como testar

> Guia completo, passo a passo, com leitura dos resultados e a bateria comparativa dos filtros: [docs/BACKTEST.md](docs/BACKTEST.md).

1. **Strategy Tester** (Ctrl+R): selecione o EA, EURUSD ou GBPUSD, M15.
2. Modelagem: **Cada tick baseado em ticks reais**.
3. Período: pelo menos 1 a 2 anos.
4. Analise fator de lucro, rebaixamento máximo (drawdown), número de operações e sequência de perdas, e não apenas o lucro final.
5. Depois do backtest, rode em **conta demo** por algumas semanas.
6. Só então use conta real, com lote mínimo (`InpRiskPct` baixo).

### Resumo de sinais descartados

Ao final de cada backtest (ou quando o EA é removido do gráfico), o EA imprime no **Diário** um resumo com prefixo `[PFT]` mostrando quantas vezes cada filtro descartou um sinal: tendência, perna, Fibonacci, gatilho, viés do CPR, largura do CPR, confluência, SL máximo, lote, margem e ordens enviadas. O resumo aparece mesmo com `InpVerbose = false`.

Use esse resumo para comparar configurações: ele mostra qual filtro está segurando mais entradas. Os filtros são avaliados em sequência, então cada sinal descartado é contado só no **primeiro** filtro que o barrou.

**Cuidados com otimização:** ajuste poucos parâmetros por vez (por exemplo `InpRR`, horário e `InpMinLegATR`). Otimizar muitos parâmetros juntos tende a ajustar o EA ao passado e piorar o resultado no futuro. Valide sempre em um período diferente do usado na otimização.

---

## Observações importantes

- O EA avalia sinais **uma vez por candle fechado**, o que reduz ruído e resultados diferentes entre backtest e operação real.
- O horário de operação usa a **hora do servidor da corretora**. Ajuste `InpStartHour` e `InpEndHour` para cobrir as sessões de Londres e Nova York na sua corretora.
- Os pivôs usam o candle D1 da corretora. O horário de fechamento do dia varia entre corretoras e pode deslocar os níveis.
- Em contas **netting**, só existe uma posição por símbolo. Em contas **hedging**, o EA também abre uma posição por vez.
- Spread, slippage e comissão afetam muito operações curtas. Prefira corretoras com spread baixo e execução rápida.
- O EA não faz martingale, grid nem aumento de lote após perdas.
- Se cada pessoa roda o EA na própria conta, o uso é pessoal. Operar o dinheiro de terceiros pode exigir autorização regulatória (CVM).

---

## Aviso

Este software é fornecido "como está", sem garantias. Resultados passados, em backtest ou em demo, não garantem resultados futuros. O uso é de responsabilidade de quem o executa.
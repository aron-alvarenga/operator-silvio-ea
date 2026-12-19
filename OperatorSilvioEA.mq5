//+------------------------------------------------------------------+
//| OperatorSilvioEA.mq5                                              |
//| Uso pessoal. Sem garantia de resultado.                           |
//|                                                                    |
//| ESTRATEGIA: pullback a favor da tendencia                          |
//|  1) Tendencia: EMA 8 > 25 > 100 > 200 (compra) ou inverso (venda) |
//|  2) Perna de impulso: ultimo swing (topo/fundo) com tamanho minimo |
//|     em ATR                                                         |
//|  3) Fibonacci: recuo entre 38.2% e 78.6% da perna                  |
//|  4) Pivot Boss: vies pelo CPR do dia anterior (preco acima/abaixo) |
//|     + opcional: largura do CPR e confluencia com Camarilla/CPR     |
//|  5) Gatilho: candle fechado a favor, fechando alem da EMA 8        |
//|  6) SL estrutural (extremo do recuo + buffer ATR), TP por RR,      |
//|     sempre enviados junto com a ordem                              |
//+------------------------------------------------------------------+
#property copyright "Uso pessoal"
#property version   "1.00"
#property description "Pullback em tendencia: EMAs 8/25/100/200 + Fibonacci + Pivot Boss"

#include <Trade/Trade.mqh>

input group "=== Geral ==="
input ulong           InpMagic        = 20261218;      // Magic number
input ENUM_TIMEFRAMES InpTF           = PERIOD_M15;    // Timeframe de operacao (< D1)
input string          InpComment      = "PFT";         // Comentario da ordem
input bool            InpVerbose      = true;          // Logs no Diario/Experts

input group "=== Tendencia (EMAs) ==="
input int InpEMA1      = 8;
input int InpEMA2      = 25;
input int InpEMA3      = 100;
input int InpEMA4      = 200;
input int InpATRPeriod = 14;

input group "=== Swing / Fibonacci ==="
input int    InpSwingStrength   = 3;      // Barras de cada lado para confirmar swing
input int    InpLookback        = 120;    // Barras analisadas para achar swings
input int    InpMaxBarsSinceLeg = 30;     // Idade maxima do fim da perna (barras)
input double InpMinLegATR       = 2.0;    // Tamanho minimo da perna (x ATR)
input double InpFibMin          = 0.382;  // Recuo minimo exigido
input double InpFibMax          = 0.786;  // Recuo maximo (alem disso invalida)
input int    InpPullbackBars    = 3;      // Toque na zona nas ultimas N barras

input group "=== Pivot Boss (CPR / Camarilla) ==="
input bool   InpUsePivotBias    = true;   // Compra acima do CPR / venda abaixo
input bool   InpUseCPRWidth     = false;  // So opera se CPR estreito (dia de tendencia)
input double InpMaxCPRWidth     = 0.35;   // Largura max. do CPR (fracao do range de ontem)
input bool   InpUseConfluence   = false;  // Zona Fib deve coincidir com um nivel de pivo
input double InpConfluenceATR   = 0.3;    // Tolerancia da confluencia (x ATR)
input double InpConfFibMin      = 0.382;  // Zona de confluencia: recuo minimo
input double InpConfFibMax      = 0.618;  // Zona de confluencia: recuo maximo

input group "=== Risco / Saidas ==="
input double InpRiskPct         = 0.5;    // Risco por operacao (% do saldo)
input double InpSLBufferATR     = 0.2;    // Folga do SL alem do extremo do recuo (x ATR)
input double InpMinSLATR        = 0.8;    // SL minimo (x ATR)
input double InpMaxSLATR        = 3.0;    // SL maximo (x ATR); acima disso nao opera
input double InpRR              = 1.5;    // Take profit = RR x distancia do SL
input bool   InpUseBE           = true;   // Mover SL para o ponto de entrada
input double InpBEPctOfTP       = 60.0;   // ...quando atingir X% do caminho ate o TP
input int    InpBEOffsetPts     = 10;     // Folga do breakeven (pontos)
input int    InpBERetrySecs     = 10;     // Espera apos falha ao mover SL (segundos)

input group "=== Protecoes ==="
input double InpMaxDailyLossPct = 2.0;    // Perda diaria maxima (% do saldo)
input int    InpMaxTradesDay    = 3;      // Max. de operacoes por dia
input int    InpMaxSpreadPts    = 30;     // Spread maximo (pontos)
input int    InpSlippagePts     = 20;     // Deslizamento maximo (pontos)
input bool   InpUseSession      = true;   // Filtrar horario (hora do servidor)
input int    InpStartHour       = 9;
input int    InpEndHour         = 19;
input int    InpFridayStopHour  = 18;     // Sem novas entradas na sexta apos esta hora (0 = desliga)

//--- globais
CTrade   trade;
int      hE1 = INVALID_HANDLE, hE2 = INVALID_HANDLE, hE3 = INVALID_HANDLE, hE4 = INVALID_HANDLE, hATR = INVALID_HANDLE;
datetime g_lastBar = 0;
datetime g_lastLeg = 0;
ulong    g_beFailTicket = 0;   // ultima posicao cuja modificacao para breakeven falhou
datetime g_beFailTime   = 0;   // momento da falha (para aguardar antes de tentar de novo)

//--- contadores de diagnostico (impressos no OnDeinit)
enum ENUM_STAT
{
   ST_BARS,          // barras novas avaliadas
   ST_HAS_POS,       // ja havia posicao aberta
   ST_BLOCKED,       // bloqueado por protecoes (sessao, spread, perda diaria, max. operacoes)
   ST_NO_DATA,       // dados/indicadores indisponiveis
   ST_TREND,         // EMAs sem alinhamento de tendencia
   ST_NO_SWING,      // swings/perna nao encontrados
   ST_LEG_DIR,       // perna contra a tendencia
   ST_LEG_OLD,       // perna mais antiga que InpMaxBarsSinceLeg
   ST_LEG_USED,      // perna ja operada
   ST_LEG_SMALL,     // perna menor que InpMinLegATR
   ST_PULLBACK_WIN,  // sem barras suficientes para o recuo
   ST_NO_PIVOTS,     // pivos indisponiveis
   ST_CPR_WIDTH,     // CPR largo (InpUseCPRWidth)
   ST_FIB_NOT_REACHED, // recuo nao chegou a InpFibMin
   ST_FIB_TOO_DEEP,  // recuo passou de InpFibMax
   ST_TRIGGER,       // candle de gatilho invalido
   ST_PIVOT_BIAS,    // contra o vies do CPR (InpUsePivotBias)
   ST_CONFLUENCE,    // sem confluencia com pivo (InpUseConfluence)
   ST_SL_MAX,        // SL estrutural acima de InpMaxSLATR
   ST_LOT_MIN,       // lote abaixo do minimo da corretora
   ST_MARGIN,        // margem livre insuficiente
   ST_ORDER_FAIL,    // falha ao enviar ordem
   ST_ORDER_OK,      // ordens enviadas
   ST_COUNT
};
string g_statName[ST_COUNT] =
{
   "Barras novas avaliadas", "Ja havia posicao aberta", "Bloqueado por protecoes",
   "Dados/indicadores indisponiveis", "Sem tendencia (EMAs)", "Swing/perna nao encontrados",
   "Perna contra a tendencia", "Perna antiga (InpMaxBarsSinceLeg)", "Perna ja operada",
   "Perna pequena (InpMinLegATR)", "Sem barras para o recuo", "Pivos indisponiveis",
   "CPR largo (InpUseCPRWidth)", "Recuo nao chegou (InpFibMin)", "Recuo profundo (InpFibMax)",
   "Gatilho invalido", "Contra o vies do CPR (InpUsePivotBias)", "Sem confluencia (InpUseConfluence)",
   "SL acima do maximo (InpMaxSLATR)", "Lote abaixo do minimo", "Margem insuficiente",
   "Falha ao enviar ordem", "Ordens enviadas"
};
int g_stat[ST_COUNT];

void Count(ENUM_STAT st) { g_stat[st]++; }
#define REJECT(st) { Count(st); return; }

struct Pivots
{
   double P, TC, BC, H3, L3, H4, L4, range;
};

//+------------------------------------------------------------------+
void Log(string s)
{
   if(InpVerbose) Print("[PFT] ", s);
}

//+------------------------------------------------------------------+
int OnInit()
{
   if(PeriodSeconds(InpTF) >= 86400)
   {
      Print("Use um timeframe menor que D1.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpFibMin >= InpFibMax || InpSwingStrength < 1 || InpLookback < 30)
   {
      Print("Parametros de Fibonacci/swing invalidos.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpConfFibMin <= 0.0 || InpConfFibMax >= 1.0 || InpConfFibMin >= InpConfFibMax)
   {
      Print("Faixa de Fibonacci da confluencia invalida (0 < min < max < 1).");
      return INIT_PARAMETERS_INCORRECT;
   }

   hE1 = iMA(_Symbol, InpTF, InpEMA1, 0, MODE_EMA, PRICE_CLOSE);
   hE2  = iMA(_Symbol, InpTF, InpEMA2, 0, MODE_EMA, PRICE_CLOSE);
   hE3  = iMA(_Symbol, InpTF, InpEMA3, 0, MODE_EMA, PRICE_CLOSE);
   hE4  = iMA(_Symbol, InpTF, InpEMA4, 0, MODE_EMA, PRICE_CLOSE);
   hATR = iATR(_Symbol, InpTF, InpATRPeriod);
   if(hE1 == INVALID_HANDLE || hE2 == INVALID_HANDLE || hE3 == INVALID_HANDLE ||
      hE4 == INVALID_HANDLE || hATR == INVALID_HANDLE)
   {
      Print("Falha ao criar indicadores.");
      return INIT_FAILED;
   }

   ArrayInitialize(g_stat, 0);
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippagePts);
   trade.SetTypeFillingBySymbol(_Symbol);
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   int h[5] = {hE1, hE2, hE3, hE4, hATR};
   for(int i = 0; i < 5; i++)
      if(h[i] != INVALID_HANDLE) IndicatorRelease(h[i]);
   PrintStats();
}

//+------------------------------------------------------------------+
//| Resumo de diagnostico: onde os sinais foram descartados           |
//+------------------------------------------------------------------+
void PrintStats()
{
   Print("[PFT] ===== Resumo de sinais (", _Symbol, " ", EnumToString(InpTF), ") =====");
   for(int i = 0; i < ST_COUNT; i++)
      Print(StringFormat("[PFT] %-42s %d", g_statName[i], g_stat[i]));
   Print("[PFT] ==============================================");
}

//+------------------------------------------------------------------+
void OnTick()
{
   if(InpUseBE) ManageBreakeven();

   if(!IsNewBar()) return;
   Count(ST_BARS);
   if(HasPosition()) REJECT(ST_HAS_POS);
   if(!TradingAllowed()) REJECT(ST_BLOCKED);
   CheckSignal();
}

//+------------------------------------------------------------------+
bool IsNewBar()
{
   datetime t = iTime(_Symbol, InpTF, 0);
   if(t == 0 || t == g_lastBar) return false;
   g_lastBar = t;
   return true;
}

//+------------------------------------------------------------------+
bool HasPosition()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == (long)InpMagic)
         return true;
   }
   return false;
}

//+------------------------------------------------------------------+
bool Buf(int handle, int count, double &arr[])
{
   ArraySetAsSeries(arr, true);
   return (CopyBuffer(handle, 0, 0, count, arr) == count);
}

//+------------------------------------------------------------------+
bool IsSwingHigh(const MqlRates &r[], int i, int s)
{
   for(int k = 1; k <= s; k++)
   {
      if(r[i].high <= r[i - k].high) return false;   // mais novas: estritamente maior
      if(r[i].high <  r[i + k].high) return false;   // mais antigas
   }
   return true;
}

bool IsSwingLow(const MqlRates &r[], int i, int s)
{
   for(int k = 1; k <= s; k++)
   {
      if(r[i].low >= r[i - k].low) return false;
      if(r[i].low >  r[i + k].low) return false;
   }
   return true;
}

//+------------------------------------------------------------------+
//| Pivot Boss: CPR + Camarilla a partir do candle D1 anterior       |
//+------------------------------------------------------------------+
bool GetPivots(Pivots &pv)
{
   double h = iHigh(_Symbol, PERIOD_D1, 1);
   double l = iLow(_Symbol, PERIOD_D1, 1);
   double c = iClose(_Symbol, PERIOD_D1, 1);
   if(h <= 0 || l <= 0 || c <= 0) return false;

   pv.range = h - l;
   pv.P  = (h + l + c) / 3.0;
   pv.BC = (h + l) / 2.0;
   pv.TC = 2.0 * pv.P - pv.BC;
   pv.H3 = c + pv.range * 1.1 / 4.0;
   pv.L3 = c - pv.range * 1.1 / 4.0;
   pv.H4 = c + pv.range * 1.1 / 2.0;
   pv.L4 = c - pv.range * 1.1 / 2.0;
   return true;
}

bool PivotInZone(const Pivots &pv, double zLo, double zHi, double tol)
{
   double lv[7] = {pv.P, pv.TC, pv.BC, pv.H3, pv.L3, pv.H4, pv.L4};
   for(int i = 0; i < 7; i++)
      if(lv[i] >= zLo - tol && lv[i] <= zHi + tol) return true;
   return false;
}

//+------------------------------------------------------------------+
void CheckSignal()
{
   int s    = InpSwingStrength;
   int need = InpLookback + s + 5;

   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, InpTF, 0, need, r) < need) REJECT(ST_NO_DATA);

   double e1[], e2[], e3[], e4[], at[];
   if(!Buf(hE1, 3, e1) || !Buf(hE2, 3, e2) || !Buf(hE3, 3, e3) || !Buf(hE4, 3, e4) || !Buf(hATR, 3, at))
      REJECT(ST_NO_DATA);

   double a = at[1];
   if(a <= 0) REJECT(ST_NO_DATA);

   bool up = (e1[1] > e2[1] && e2[1] > e3[1] && e3[1] > e4[1] && r[1].close > e4[1]);
   bool dn = (e1[1] < e2[1] && e2[1] < e3[1] && e3[1] < e4[1] && r[1].close < e4[1]);
   if(!up && !dn) REJECT(ST_TREND);

   //--- swings mais recentes
   int idxH = -1, idxL = -1;
   for(int i = s + 1; i <= InpLookback && (idxH < 0 || idxL < 0); i++)
   {
      if(idxH < 0 && IsSwingHigh(r, i, s)) idxH = i;
      if(idxL < 0 && IsSwingLow(r, i, s))  idxL = i;
   }
   if(idxH < 0 || idxL < 0) REJECT(ST_NO_SWING);

   //--- perna de impulso: do swing oposto anterior ate o swing mais recente
   bool longLeg;
   int  endIdx, startIdx = -1;
   if(idxH < idxL)   // swing mais recente e um topo -> perna de alta
   {
      longLeg = true;
      endIdx  = idxH;
      for(int i = idxH + 1; i <= InpLookback; i++)
         if(IsSwingLow(r, i, s)) { startIdx = i; break; }
   }
   else              // swing mais recente e um fundo -> perna de baixa
   {
      longLeg = false;
      endIdx  = idxL;
      for(int i = idxL + 1; i <= InpLookback; i++)
         if(IsSwingHigh(r, i, s)) { startIdx = i; break; }
   }
   if(startIdx < 0) REJECT(ST_NO_SWING);
   if(longLeg && !up) REJECT(ST_LEG_DIR);
   if(!longLeg && !dn) REJECT(ST_LEG_DIR);
   if(endIdx > InpMaxBarsSinceLeg) REJECT(ST_LEG_OLD);

   datetime legKey = r[endIdx].time;
   if(legKey == g_lastLeg) REJECT(ST_LEG_USED);   // ja operou esta perna

   double legH, legL;
   if(longLeg) { legH = r[endIdx].high; legL = r[startIdx].low; }
   else        { legL = r[endIdx].low;  legH = r[startIdx].high; }
   double range = legH - legL;
   if(range < InpMinLegATR * a) REJECT(ST_LEG_SMALL);

   int n = MathMin(InpPullbackBars, endIdx - 1);
   if(n < 1) REJECT(ST_PULLBACK_WIN);

   Pivots pv;
   bool havePv = GetPivots(pv);
   if((InpUsePivotBias || InpUseCPRWidth || InpUseConfluence) && !havePv) REJECT(ST_NO_PIVOTS);

   if(InpUseCPRWidth && pv.range > 0)
      if(MathAbs(pv.TC - pv.BC) > InpMaxCPRWidth * pv.range) REJECT(ST_CPR_WIDTH);

   double tol = InpConfluenceATR * a;

   if(longLeg)
   {
      double lvMin = legH - InpFibMin * range;   // recuo minimo
      double lvMax = legH - InpFibMax * range;   // recuo maximo

      double lowSince = r[1].low;
      for(int k = 2; k < endIdx; k++) lowSince = MathMin(lowSince, r[k].low);
      double lowRecent = r[1].low;
      for(int k = 2; k <= n; k++) lowRecent = MathMin(lowRecent, r[k].low);

      if(lowRecent > lvMin) REJECT(ST_FIB_NOT_REACHED);   // nao chegou na zona
      if(lowSince  < lvMax) REJECT(ST_FIB_TOO_DEEP);      // recuou demais

      if(!(r[1].close > r[1].open && r[1].close > e1[1])) REJECT(ST_TRIGGER);   // gatilho

      if(InpUsePivotBias && r[1].close <= MathMax(pv.TC, pv.BC)) REJECT(ST_PIVOT_BIAS);
      if(InpUseConfluence &&
         !PivotInZone(pv, legH - InpConfFibMax * range, legH - InpConfFibMin * range, tol)) REJECT(ST_CONFLUENCE);

      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double slDist = ask - (lowSince - InpSLBufferATR * a);
      Log("Sinal COMPRA | perna " + DoubleToString(legL, _Digits) + " -> " + DoubleToString(legH, _Digits));
      g_lastLeg = legKey;
      OpenTrade(true, slDist, a);
   }
   else
   {
      double lvMin = legL + InpFibMin * range;
      double lvMax = legL + InpFibMax * range;

      double highSince = r[1].high;
      for(int k = 2; k < endIdx; k++) highSince = MathMax(highSince, r[k].high);
      double highRecent = r[1].high;
      for(int k = 2; k <= n; k++) highRecent = MathMax(highRecent, r[k].high);

      if(highRecent < lvMin) REJECT(ST_FIB_NOT_REACHED);
      if(highSince  > lvMax) REJECT(ST_FIB_TOO_DEEP);

      if(!(r[1].close < r[1].open && r[1].close < e1[1])) REJECT(ST_TRIGGER);

      if(InpUsePivotBias && r[1].close >= MathMin(pv.TC, pv.BC)) REJECT(ST_PIVOT_BIAS);
      if(InpUseConfluence &&
         !PivotInZone(pv, legL + InpConfFibMin * range, legL + InpConfFibMax * range, tol)) REJECT(ST_CONFLUENCE);

      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double slDist = (highSince + InpSLBufferATR * a) - bid;
      Log("Sinal VENDA | perna " + DoubleToString(legH, _Digits) + " -> " + DoubleToString(legL, _Digits));
      g_lastLeg = legKey;
      OpenTrade(false, slDist, a);
   }
}

//+------------------------------------------------------------------+
void OpenTrade(bool isBuy, double slDist, double atr)
{
   double point    = _Point;
   double spread   = (double)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * point;
   double stopsLvl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * point;
   double minDist  = (stopsLvl + spread) * 1.1;

   slDist = MathMax(slDist, InpMinSLATR * atr);
   if(slDist > InpMaxSLATR * atr)
   {
      Log("SL estrutural maior que o maximo permitido. Operacao ignorada.");
      REJECT(ST_SL_MAX);
   }
   slDist = MathMax(slDist, minDist);
   double tpDist = MathMax(slDist * InpRR, minDist);

   double price = isBuy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double sl = isBuy ? price - slDist : price + slDist;
   double tp = isBuy ? price + tpDist : price - tpDist;
   sl = NormalizeDouble(sl, _Digits);
   tp = NormalizeDouble(tp, _Digits);

   double lots = CalcLots(slDist, isBuy, price);
   if(lots <= 0) return;

   bool ok = isBuy ? trade.Buy(lots, _Symbol, 0, sl, tp, InpComment)
                   : trade.Sell(lots, _Symbol, 0, sl, tp, InpComment);
   if(ok)
   {
      Count(ST_ORDER_OK);
      Log(StringFormat("Ordem enviada: %s %.2f lotes | SL %s | TP %s",
                       isBuy ? "BUY" : "SELL", lots, DoubleToString(sl, _Digits), DoubleToString(tp, _Digits)));
   }
   else
   {
      Count(ST_ORDER_FAIL);
      Log("Falha ao enviar ordem: " + trade.ResultRetcodeDescription());
   }
}

//+------------------------------------------------------------------+
double CalcLots(double slDist, bool isBuy, double price)
{
   double risk = AccountInfoDouble(ACCOUNT_BALANCE) * InpRiskPct / 100.0;
   double tickVal = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(tickVal <= 0) tickVal = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tickVal <= 0 || tickSize <= 0 || slDist <= 0) return 0;

   double lossPerLot = slDist / tickSize * tickVal;
   double lots = risk / lossPerLot;

   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double minL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(step <= 0) step = 0.01;

   lots = MathFloor(lots / step) * step;
   if(lots < minL)
   {
      Log("Lote calculado abaixo do minimo da corretora (risco ficaria acima do configurado). Ignorado.");
      Count(ST_LOT_MIN);
      return 0;
   }
   lots = MathMin(lots, maxL);
   int digits = (int)MathMax(0, MathCeil(-MathLog10(step)));
   lots = NormalizeDouble(lots, digits);

   double margin = 0;
   if(OrderCalcMargin(isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, lots, price, margin))
   {
      if(margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE) * 0.9)
      {
         Log("Margem livre insuficiente.");
         Count(ST_MARGIN);
         return 0;
      }
   }
   return lots;
}

//+------------------------------------------------------------------+
//| Protecoes                                                         |
//+------------------------------------------------------------------+
bool TradingAllowed()
{
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED)) return false;

   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);

   if(InpUseSession)
   {
      bool in;
      if(InpStartHour < InpEndHour) in = (dt.hour >= InpStartHour && dt.hour < InpEndHour);
      else                          in = (dt.hour >= InpStartHour || dt.hour < InpEndHour);
      if(!in) return false;
   }
   if(InpFridayStopHour > 0 && dt.day_of_week == 5 && dt.hour >= InpFridayStopHour) return false;

   if(SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) > InpMaxSpreadPts) return false;

   double pnl = TodayPnL();
   double startBal = AccountInfoDouble(ACCOUNT_BALANCE) - pnl;
   if(pnl < 0 && -pnl >= startBal * InpMaxDailyLossPct / 100.0)
   {
      Log("Limite de perda diaria atingido. Sem novas entradas hoje.");
      return false;
   }
   if(TradesToday() >= InpMaxTradesDay) return false;
   return true;
}

double TodayPnL()
{
   datetime start = iTime(_Symbol, PERIOD_D1, 0);
   if(!HistorySelect(start, TimeCurrent() + 60)) return 0;
   double p = 0;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
   {
      ulong t = HistoryDealGetTicket(i);
      if(t == 0) continue;
      if(HistoryDealGetInteger(t, DEAL_MAGIC) != (long)InpMagic) continue;
      if(HistoryDealGetString(t, DEAL_SYMBOL) != _Symbol) continue;
      p += HistoryDealGetDouble(t, DEAL_PROFIT) + HistoryDealGetDouble(t, DEAL_SWAP)
         + HistoryDealGetDouble(t, DEAL_COMMISSION);
   }
   return p;
}

int TradesToday()
{
   datetime start = iTime(_Symbol, PERIOD_D1, 0);
   if(!HistorySelect(start, TimeCurrent() + 60)) return 0;
   int c = 0;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
   {
      ulong t = HistoryDealGetTicket(i);
      if(t == 0) continue;
      if(HistoryDealGetInteger(t, DEAL_MAGIC) != (long)InpMagic) continue;
      if(HistoryDealGetString(t, DEAL_SYMBOL) != _Symbol) continue;
      if(HistoryDealGetInteger(t, DEAL_ENTRY) == DEAL_ENTRY_IN) c++;
   }
   return c;
}

//+------------------------------------------------------------------+
//| Breakeven (sem estado: usa a distancia ate o TP)                  |
//+------------------------------------------------------------------+
void ManageBreakeven()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol || PositionGetInteger(POSITION_MAGIC) != (long)InpMagic) continue;

      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl   = PositionGetDouble(POSITION_SL);
      double tp   = PositionGetDouble(POSITION_TP);
      if(sl <= 0 || tp <= 0) continue;

      // falhou ha pouco: aguarda antes de reenviar (evita pedido recusado a cada tick)
      if(tk == g_beFailTicket && TimeCurrent() - g_beFailTime < InpBERetrySecs) continue;

      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double stopsLvl  = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
      double freezeLvl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * _Point;
      double minNewSL  = MathMax(stopsLvl, freezeLvl);
      long type = PositionGetInteger(POSITION_TYPE);

      double newSL = 0;
      bool   send  = false;
      if(type == POSITION_TYPE_BUY)
      {
         double need = (tp - open) * InpBEPctOfTP / 100.0;
         newSL = NormalizeDouble(open + InpBEOffsetPts * _Point, _Digits);
         send  = (bid - open >= need && sl < newSL &&
                  bid - newSL > minNewSL &&   // novo SL: stops level e freeze level
                  bid - sl > freezeLvl &&     // SL atual fora da zona de congelamento
                  tp - bid > freezeLvl);      // TP atual (reenviado) fora da zona de congelamento
      }
      else if(type == POSITION_TYPE_SELL)
      {
         double need = (open - tp) * InpBEPctOfTP / 100.0;
         newSL = NormalizeDouble(open - InpBEOffsetPts * _Point, _Digits);
         send  = (open - ask >= need && sl > newSL &&
                  newSL - ask > minNewSL &&
                  sl - ask > freezeLvl &&
                  ask - tp > freezeLvl);
      }
      if(!send) continue;

      if(trade.PositionModify(tk, newSL, tp))
      {
         if(tk == g_beFailTicket) g_beFailTicket = 0;
         Log("Breakeven aplicado: SL " + DoubleToString(newSL, _Digits));
      }
      else
      {
         g_beFailTicket = tk;
         g_beFailTime   = TimeCurrent();
         Log(StringFormat("Falha ao mover SL para breakeven (retcode %u: %s). Nova tentativa em %d s.",
                          trade.ResultRetcode(), trade.ResultRetcodeDescription(), InpBERetrySecs));
      }
   }
}
//+------------------------------------------------------------------+

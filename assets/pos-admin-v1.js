(function(){'use strict';window.createPerfumePOS=function(opts){const root=opts.root;if(!root)return null;const style=document.createElement('style');style.textContent="#adminPOS{padding:18px;min-width:0}#adminPOS [hidden]{display:none!important}#adminPOS h2,#adminPOS h3{margin:0 0 10px}#adminPOS h2{font-size:24px}#adminPOS h3{font-size:16px}#adminPOS p{margin:4px 0 10px}#adminPOS small,#adminPOS .pos-note{color:var(--muted);font-size:12px;line-height:1.55}#adminPOS button{border:1px solid var(--ink);border-radius:9px;padding:10px 12px;background:var(--ink);color:#fff;font:inherit;font-size:12px;font-weight:700;cursor:pointer}#adminPOS button.pos-secondary,#adminPOS .pos-bottles button{background:var(--card);border-color:var(--line);color:var(--ink)}#adminPOS button:disabled{opacity:.45;cursor:default}#adminPOS button:focus-visible,#adminPOS input:focus,#adminPOS select:focus{outline:2px solid var(--gold);outline-offset:1px}#adminPOS input,#adminPOS select{width:100%;min-width:0;box-sizing:border-box;border:1px solid var(--line);border-radius:9px;padding:10px 11px;background:var(--card);color:var(--ink);font:inherit;font-size:16px}#adminPOS label{display:grid;gap:6px;margin:10px 0;font-size:12px;font-weight:600}#adminPOS .pos-head,#adminPOS .pos-shift,#adminPOS .pos-row,#adminPOS .pos-total,#adminPOS .pos-cost{display:flex;align-items:center;justify-content:space-between;gap:10px}#adminPOS .pos-head{margin-bottom:10px;flex-wrap:wrap}#adminPOS .pos-head h3{margin:0}#posStore{color:var(--muted);font-size:12px}#adminPOS .pos-notice{padding:10px 12px;border:1px solid var(--line);background:#f7f3eb;border-radius:10px;font-size:12px;line-height:1.5;margin:10px 0}#adminPOS .pos-notice[data-error=true],#posFormStatus[data-error=true]{color:var(--red)}#adminPOS .pos-shift{border:1px solid var(--line);border-radius:12px;padding:12px;margin:10px 0}#adminPOS .pos-shift small{display:block}#adminPOS .pos-kpis{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:8px;margin:12px 0}#adminPOS .pos-kpis div{padding:12px;background:#f6f2ec;border-radius:10px;font-size:11px;color:var(--muted)}#adminPOS .pos-kpis strong{display:block;font-size:19px;color:var(--ink);margin-top:5px;overflow-wrap:anywhere}#adminPOS .pos-tabs{display:flex;gap:14px;overflow-x:auto;margin:14px 0 20px;padding:12px;background:#f7f5f0;border:1px solid var(--line);border-radius:12px;scrollbar-width:thin}#adminPOS .pos-nav-group{flex:0 0 auto;min-width:0}#adminPOS .pos-nav-group+ .pos-nav-group{border-left:1px solid var(--line);padding-left:14px}#adminPOS .pos-nav-group>span{display:block;color:var(--muted);font-size:10px;font-weight:800;letter-spacing:.04em;margin:0 0 7px 5px}#adminPOS .pos-nav-links{display:flex;gap:4px}#adminPOS .pos-tabs button{background:transparent;color:var(--muted);border:1px solid transparent;border-radius:8px;white-space:nowrap;min-height:40px;padding:9px 11px}#adminPOS .pos-tabs button[aria-pressed=true]{color:var(--ink);background:#fff;border-color:#d6c3a2;box-shadow:0 2px 6px #211b1109}#adminPOS .pos-disclosure summary{display:flex;align-items:center;gap:10px;font-weight:750;font-size:13px;cursor:pointer;list-style:none}#adminPOS .pos-disclosure summary::-webkit-details-marker{display:none}#adminPOS .pos-disclosure summary span{flex:1}#adminPOS .pos-disclosure summary:after{content:\"›\";font-size:20px;line-height:1;color:var(--muted)}#adminPOS .pos-disclosure[open] summary{margin-bottom:13px}#adminPOS .pos-disclosure[open] summary:after{transform:rotate(90deg)}@media(max-width:600px){#adminPOS{padding:12px}#adminPOS .pos-tabs{gap:9px;padding:9px;margin:12px 0}#adminPOS .pos-nav-group+ .pos-nav-group{padding-left:9px}#adminPOS .pos-tabs button{padding:9px 10px}}#adminPOS .pos-sale-grid{display:grid;grid-template-columns:minmax(0,1.15fr) minmax(0,1fr);gap:12px}#adminPOS .pos-card{padding:13px;border:1px solid var(--line);border-radius:12px;min-width:0}#adminPOS .pos-list{max-height:48vh;overflow:auto;margin:8px 0 14px}#adminPOS .pos-row{padding:10px 0;border-bottom:1px solid var(--line);min-width:0}#adminPOS .pos-row:last-child{border-bottom:0}#adminPOS .pos-item{flex:1;min-width:0;overflow-wrap:anywhere;font-size:13px}#adminPOS .pos-item small{display:block}#adminPOS .pos-row img{width:38px;height:48px;object-fit:cover;border-radius:6px}#adminPOS .pos-bottles{display:flex;flex-wrap:wrap;gap:5px;margin:8px 0}#adminPOS .pos-total{border-top:1px solid var(--line);padding:14px 0;margin-top:8px}#adminPOS .pos-total strong{font-size:24px}#adminPOS .pos-cost{font-size:12px;color:var(--muted)}#adminPOS .pos-full{width:100%;min-height:44px;margin:8px 0}#adminPOS .pos-cart-controls{display:flex;gap:4px;align-items:center;flex-wrap:wrap;margin-top:6px}#adminPOS .pos-cart-controls input{width:78px;font-size:14px;padding:6px}#adminPOS .pos-cart-controls button{padding:6px 9px}#adminPOS dialog{border:1px solid var(--line);border-radius:16px;width:min(460px,calc(100% - 24px));max-height:85dvh;padding:18px;color:var(--ink);background:var(--card)}#adminPOS dialog::backdrop{background:#211b1680}#adminPOS details{border:1px solid var(--line);border-radius:10px;padding:10px;margin:8px 0}#adminPOS details summary{cursor:pointer;font-size:13px;font-weight:700}#adminPOS details p{white-space:pre-wrap;overflow-wrap:anywhere;font-size:12px}#adminPOS .pos-empty{padding:14px 0;color:var(--muted);font-size:13px}@media(max-width:700px){#adminPOS{padding:12px}#adminPOS .pos-sale-grid{grid-template-columns:1fr}#adminPOS .pos-kpis{grid-template-columns:repeat(2,minmax(0,1fr))}#adminPOS .pos-list{max-height:32vh}}";style.textContent+=`
#adminPOS .pos-tabs{overflow:visible;margin:10px 0 16px}
#adminPOS .pos-nav-group{flex:1;min-width:0}
#adminPOS .pos-nav-group>span{display:none}
#adminPOS .pos-nav-links{flex-wrap:wrap;gap:6px}
#adminPOS .pos-tabs button{font-size:13px;min-height:44px}
#adminPOS[data-pos-active-tab="sale"] #posDailyContext>:not(.pos-shift){display:none!important}
#adminPOS[data-pos-active-tab="sale"] .pos-sale-grid{align-items:start;gap:16px}
#adminPOS[data-pos-active-tab="sale"] .pos-sale-grid>.pos-card{padding:16px}
#adminPOS[data-pos-active-tab="sale"] #posQuery{min-height:48px}
#adminPOS[data-pos-active-tab="sale"] #posCatalog{max-height:46dvh}
#adminPOS[data-pos-active-tab="sale"] #posPay{min-height:54px;font-size:16px}
#adminPOS[data-pos-active-tab="sale"] #posTotal{font-size:30px}
#adminPOS[data-pos-active-tab="sale"] #posCart{max-height:45dvh;overflow:auto}
@media(min-width:701px){#adminPOS[data-pos-active-tab="sale"] .pos-sale-grid>.pos-card:last-child{position:sticky;top:12px}}
@media(max-width:700px){#adminPOS[data-pos-active-tab="sale"] #posCatalog{max-height:32dvh}#adminPOS[data-pos-active-tab="sale"] #posCart{max-height:none}}
`;document.head.append(style);root.innerHTML="<div class=\"pos-head\"><div><h2 id=\"posWorkspaceHeading\">Кассир</h2><p id=\"posStore\"></p></div><button type=\"button\" class=\"pos-secondary\" id=\"posRefresh\">Обновить</button></div>\n<div class=\"pos-notice\" id=\"posStatus\" role=\"status\">Подключение к кассовой базе…</div>\n<nav class=\"pos-tabs pos-grouped-nav\" aria-label=\"Разделы кассы\"><div class=\"pos-nav-group\"><span>Продажи и смены</span><div class=\"pos-nav-links\"><button type=\"button\" data-pos-tab=\"sale\" aria-pressed=\"true\">Новый чек</button><button type=\"button\" data-pos-tab=\"orders\" aria-pressed=\"false\">Интернет-заказы</button><button type=\"button\" data-pos-tab=\"history\" aria-pressed=\"false\">Чеки</button><button type=\"button\" data-pos-tab=\"shifts\" aria-pressed=\"false\">Смены</button></div></div><div class=\"pos-nav-group\"><span>Склад</span><div class=\"pos-nav-links\"><button type=\"button\" data-pos-tab=\"stock\" aria-pressed=\"false\">Остатки</button><button type=\"button\" data-pos-tab=\"mix\" aria-pressed=\"false\">Калькулятор смешивания</button><button type=\"button\" data-pos-tab=\"purchases\" aria-pressed=\"false\">Закупки</button><button type=\"button\" data-pos-tab=\"assortment\" aria-pressed=\"false\">Ассортимент</button></div></div><div class=\"pos-nav-group\"><span>Отчётность</span><div class=\"pos-nav-links\"><button type=\"button\" data-pos-tab=\"finance\" aria-pressed=\"false\">Финансы</button><button type=\"button\" data-pos-tab=\"journal\" aria-pressed=\"false\">Журнал</button></div></div></nav>\n<section id=\"posMainCash\" class=\"pos-card\" style=\"margin:12px 0 16px;padding:18px;background:#30251c;color:#fff4df;border-color:#30251c\"><div style=\"font-size:12px;font-weight:750;letter-spacing:.06em\">Главная касса</div><strong id=\"posMainTotal\" style=\"display:block;font-size:clamp(25px,6vw,36px);line-height:1.2;margin:9px 0 14px;overflow-wrap:anywhere\">—</strong><div style=\"display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:10px\"><div style=\"padding:12px;background:#ffffff0d;border:1px solid #ffffff25;border-radius:11px;min-width:0\"><span style=\"font-size:12px;color:#e0cba6\">Наличные</span><strong id=\"posMainCashValue\" style=\"display:block;font-size:clamp(16px,4vw,23px);margin-top:5px;overflow-wrap:anywhere\">—</strong></div><div style=\"padding:12px;background:#ffffff0d;border:1px solid #ffffff25;border-radius:11px;min-width:0\"><span style=\"font-size:12px;color:#e0cba6\">СБП</span><strong id=\"posMainSbp\" style=\"display:block;font-size:clamp(16px,4vw,23px);margin-top:5px;overflow-wrap:anywhere\">—</strong></div></div><p id=\"posMainNote\" style=\"font-size:11px;color:#e0cba6;line-height:1.5;margin:10px 0 0\">Расчётный остаток выбранного магазина.</p></section><div id=\"posDailyContext\"><div class=\"pos-shift\"><div><strong id=\"posShiftState\">Состояние смены неизвестно</strong><small id=\"posShiftTime\"></small></div><button type=\"button\" id=\"posShiftAction\" disabled>Открыть смену</button></div>\n<details class=\"pos-card pos-disclosure\" style=\"margin-top:12px\"><summary><span>Наличные в кассе</span><strong id=\"posExpectedCash\">—</strong></summary><div class=\"pos-cost\"><span>Размен на начало смены</span><strong id=\"posOpeningCash\">—</strong></div><div class=\"pos-cost\"><span>Внесено</span><strong id=\"posCashIn\">—</strong></div><div class=\"pos-cost\"><span>Изъято</span><strong id=\"posCashOut\">—</strong></div><div class=\"pos-cost\"><span>Возвраты наличными</span><strong id=\"posCashRefund\">—</strong></div><div class=\"pos-cost\"><span>Расходы наличными</span><strong id=\"posCashExpense\">—</strong></div><div class=\"pos-bottles\" style=\"margin-top:10px\"><button id=\"posCashInBtn\" type=\"button\">+ Внести</button><button id=\"posCashOutBtn\" type=\"button\">− Изъять</button></div><p class=\"pos-note\">Изъятие требует категории и комментария. Инкассация и закупка не уменьшают прибыль повторно. Для доставки, учтённой в заказе, предусмотрена специальная отметка.</p></details><h3 style=\"margin-top:16px\">Текущая смена</h3><div class=\"pos-kpis\"><div>Выручка<strong id=\"posRevenue\">—</strong></div><div>Чеков<strong id=\"posSales\">—</strong></div><div>Наличные за смену<strong id=\"posCash\">—</strong></div><div>Чистая прибыль за день<strong id=\"posProfit\">—</strong></div></div>\n<details class=\"pos-card pos-disclosure\" style=\"margin-top:14px\"><summary><span>Операционный день</span><small id=\"posDay\">—</small></summary><div class=\"pos-kpis\" style=\"margin:8px 0\"><div>Продажи в магазине<strong id=\"posDayRetail\">—</strong><small id=\"posDayRetailCount\"></small></div><div>Интернет-заказы<strong id=\"posDayOnline\">—</strong><small id=\"posDayOnlineCount\"></small></div><div>Общая выручка<strong id=\"posDayTotal\">—</strong></div><div>Всего продаж<strong id=\"posDayCount\">—</strong></div></div><div class=\"pos-kpis\" style=\"margin:8px 0\"><div>Наличные<strong id=\"posDayCash\">—</strong></div><div>СБП<strong id=\"posDaySbp\">—</strong></div><div>Без способа оплаты<strong id=\"posDayUnclassified\">—</strong></div></div><div class=\"pos-cost\"><span>Доставка за наш счёт</span><strong id=\"posDayDelivery\">—</strong></div><div class=\"pos-cost\"><span>Интернет-выручка за вычетом доставки</span><strong id=\"posDayAfterDelivery\">—</strong></div><div class=\"pos-cost\"><span>Возвраты магазина (уже вычтены)</span><strong id=\"posDayRefund\">—</strong></div><div class=\"pos-cost\"><span>Фактические расходы (справочно)</span><strong id=\"posDayExpense\">—</strong></div><div class=\"pos-cost\"><span>Фиксированные расходы за день</span><strong id=\"posDayFixed\">—</strong></div><div class=\"pos-cost\"><span>Чистая прибыль за день</span><strong id=\"posDayNet\">—</strong></div><div class=\"pos-cost\"><span>Известная себестоимость интернет-заказов</span><strong id=\"posDayOnlineCost\">—</strong></div><p class=\"pos-note\" id=\"posDayStatus\">Подключение к CRM…</p><button id=\"posDayEditBtn\" type=\"button\" class=\"pos-secondary pos-full\">Редактировать операционный день</button></details></div>\n<section data-pos-pane=\"sale\"><div class=\"pos-sale-grid\"><div class=\"pos-card\"><h3>Каталог</h3><input id=\"posQuery\" type=\"search\" placeholder=\"Название или бренд аромата\" autocomplete=\"off\" aria-label=\"Поиск по каталогу\"><div id=\"posCatalog\" class=\"pos-list\"></div><h3>Добавить флакон</h3><div id=\"posBottles\" class=\"pos-bottles\"></div><small>Флаконы в чеке — 0 ₽. Себестоимость учитывается отдельно.</small></div><div class=\"pos-card\"><div class=\"pos-head\"><h3>Текущий чек</h3><button class=\"pos-secondary\" id=\"posClear\">Очистить</button></div><div id=\"posCart\"></div><label style=\"display:flex;align-items:center;gap:8px\"><input id=\"posAtCost\" type=\"checkbox\" style=\"width:19px;height:19px;flex:none;accent-color:var(--gold)\"><span>Пробить чек по себестоимости</span></label><div id=\"posCostCommentField\" hidden><label>Комментарий к покупке по себестоимости *<input id=\"posSaleComment\" type=\"text\" maxlength=\"220\" placeholder=\"Например, покупка для себя\"></label><p class=\"pos-note\">Стоимость ароматов, флаконов и упаковки без наценки. Комментарий обязателен.</p></div><div class=\"pos-total\"><span>Итого</span><strong id=\"posTotal\">0 ₽</strong></div><div class=\"pos-cost\">Себестоимость <strong id=\"posCost\">—</strong></div><label>Способ оплаты<select id=\"posPayment\"><option value=\"\">Выберите способ</option><option value=\"cash\">Наличные</option><option value=\"sbp\">СБП</option></select></label><button id=\"posPay\" class=\"pos-full\" disabled>Завершить продажу</button><small id=\"posPayHint\"></small></div></div></section>\n<section data-pos-pane=\"mix\" hidden><h3>Калькулятор смешивания</h3><div id=\"posMixMount\"></div></section><section data-pos-pane=\"stock\" hidden><div class=\"pos-head\"><h3>Остатки и инвентаризация</h3><button type=\"button\" class=\"pos-secondary\" id=\"posOpenMix\">Калькулятор смешивания</button><button id=\"posStockAdd\" disabled>Операция склада</button></div><div style=\"display:flex;gap:8px;flex-wrap:wrap;margin:10px 0\"><button id=\"posInventoryStart\" disabled>Начать инвентаризацию</button><button id=\"posInventoryHistory\" disabled>История сверок</button></div><input id=\"posStockQuery\" type=\"search\" placeholder=\"Найти товар на складе\" aria-label=\"Поиск товара\"><div class=\"pos-kpis\" style=\"margin:10px 0\"><div>Мало остатков<strong id=\"posLowCount\">—</strong></div><div>Нет в наличии<strong id=\"posZeroCount\">—</strong></div><div>Не внесены<strong id=\"posUnsetCount\">—</strong></div></div><label>Показать<select id=\"posStockFilter\"><option value=\"all\">Все позиции</option><option value=\"low\">Заканчиваются</option><option value=\"zero\">Нет в наличии</option><option value=\"unset\">Остаток не задан</option><option value=\"bottles\">Флаконы</option></select></label><p class=\"pos-note\">Пороги остатков настраиваются отдельно для каждой позиции во вкладке «Закупки».</p><div id=\"posStockList\"></div></section>\n<section data-pos-pane=\"purchases\" hidden><div class=\"pos-head\"><h3>План закупок</h3><button id=\"posBuyRefresh\">Обновить</button></div><div class=\"pos-kpis\"><div>В наличии<strong id=\"posBuyOk\">—</strong></div><div>Заканчиваются<strong id=\"posBuyLow\">—</strong></div><div>Нет в наличии<strong id=\"posBuyZero\">—</strong></div><div>Не внесены<strong id=\"posBuyUnset\">—</strong></div></div><label>Период скорости продаж<select id=\"posBuyDays\"><option value=\"7\">7 дней</option><option value=\"14\">14 дней</option><option value=\"30\" selected>30 дней</option><option value=\"60\">60 дней</option></select></label><p class=\"pos-note\">Скорость расхода по проведённым продажам и возвратам за завершённые дни. Прогноз после 7 дней наблюдения; ориентир — запас на 14 дней.</p><input id=\"posBuyQuery\" type=\"search\" placeholder=\"Поиск аромата или упаковки\"><label>Показать<select id=\"posBuyFilter\"><option value=\"buy\">К закупке</option><option value=\"all\">Все позиции и настройки</option><option value=\"unset\">Остатки не внесены</option></select></label><div style=\"display:flex;gap:8px;flex-wrap:wrap;margin:10px 0\"><button id=\"posBuyCopy\" disabled>Копировать закупки</button><button id=\"posBuyExcel\" disabled>Excel</button></div><p id=\"posBuyStatus\" class=\"pos-note\"></p><div id=\"posBuyList\"></div></section><section data-pos-pane=\"orders\" hidden><div class=\"pos-head\"><h3>Интернет-заказы</h3><button class=\"pos-secondary\" id=\"posOrdersRefresh\">Обновить</button></div><p class=\"pos-note\">Каждый интернет-заказ — отдельный чек. Ароматы и объёмы из заказа, флаконы и доставка вводятся вручную. Статус можно менять здесь. Выручка и списание склада — при статусе «Выполнен».</p><label>Статус заказа<select id=\"posOrderFilter\"><option value=\"all\">Все заказы</option><option value=\"active\">В работе</option><option value=\"done\">Выполнены</option><option value=\"cancelled\">Отменены</option></select></label><div id=\"posOrders\"></div></section>\n<section data-pos-pane=\"journal\" hidden><div class=\"pos-head\"><h3>Журнал операций</h3><button id=\"posJournalRun\">Обновить</button></div><p class=\"pos-note\">История действий по выбранному магазину. Время московское. Записи доступны только для просмотра.</p><div style=\"display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:8px\"><label>С<input type=\"date\" id=\"posJournalFrom\"></label><label>По<input type=\"date\" id=\"posJournalTo\"></label></div><label>Тип операции<select id=\"posJournalCategory\"><option value=\"all\">Все операции</option><option value=\"sales\">Продажи и возвраты</option><option value=\"cash\">Деньги и расходы</option><option value=\"stock\">Склад и инвентаризация</option><option value=\"shifts\">Смены</option><option value=\"orders\">Интернет-заказы</option><option value=\"settings\">Настройки закупок</option></select></label><input id=\"posJournalQuery\" type=\"search\" maxlength=\"160\" placeholder=\"Товар, номер чека, комментарий\"><p id=\"posJournalStatus\" class=\"pos-note\"></p><div id=\"posJournalList\"></div><button id=\"posJournalMore\" class=\"pos-secondary\" hidden>Показать ещё</button></section><section data-pos-pane=\"shifts\" hidden><div class=\"pos-card\" style=\"margin-bottom:16px\"><h3>Редактирование операционного дня</h3><label>Дата (МСК)<input id=\"posEditDay\" type=\"date\"></label><button id=\"posLoadDay\" class=\"pos-secondary\" type=\"button\">Показать операции дня</button><div id=\"posDayRecords\" style=\"margin-top:12px\"></div></div><h3>Журнал закрытых смен</h3><div id=\"posShiftJournal\"></div><h3 style=\"margin-top:16px\">Движение наличных</h3><div id=\"posCashJournal\"></div></section><section data-pos-pane=\"assortment\" hidden><div class=\"pos-head\"><h3>Аналитика ассортимента</h3><button id=\"posAssortRefresh\">Обновить</button></div><label>Период<select id=\"posAssortDays\"><option value=\"30\">30 дней</option><option value=\"60\">60 дней</option><option value=\"90\">90 дней</option></select></label><label>ABC по показателю<select id=\"posAssortMetric\"><option value=\"ml\">Объём · все каналы</option><option value=\"retail_revenue\">Выручка · розница</option><option value=\"retail_profit\">Валовая прибыль · розница</option></select></label><div id=\"posAssortSummary\"></div><input id=\"posAssortQuery\" type=\"search\" placeholder=\"Поиск аромата\"><label>Показать<select id=\"posAssortFilter\"><option value=\"all\">Все ароматы</option><option value=\"A\">A · лидеры</option><option value=\"B\">B · стабильные</option><option value=\"C\">C · малый вклад</option><option value=\"idle\">Без продаж от 30 дней</option><option value=\"stock\">По стоимости запасов</option><option value=\"turn\">По оборачиваемости</option><option value=\"margin\">По маржинальности розницы</option></select></label><div id=\"posAssortList\"></div></section><section data-pos-pane=\"finance\" hidden><div class=\"pos-head\"><h3>Финансы</h3><button type=\"button\" id=\"posExpenseAdd\">Добавить расход</button></div><div class=\"pos-card\"><h3>Отчёт за период</h3><label>С<input type=\"date\" id=\"posReportFrom\"></label><label>По<input type=\"date\" id=\"posReportTo\"></label><button type=\"button\" id=\"posReportRun\">Показать отчёт</button> <button type=\"button\" class=\"pos-secondary\" id=\"posExcelExport\">↓ Скачать Excel</button><p id=\"posExcelStatus\" role=\"status\" class=\"pos-note\"></p><div id=\"posPeriodReport\"></div></div><h3 style=\"margin-top:16px\">Последние расходы</h3><div id=\"posExpenseHistory\"></div></section><section data-pos-pane=\"history\" hidden><h3>Последние продажи</h3><div id=\"posHistory\"></div><h3>Возвраты</h3><div id=\"posRefundHistory\"></div><div id=\"posHistoryStock\"><h3>Движение склада</h3><div id=\"posMoves\"></div></div></section>\n<dialog id=\"posDialog\" aria-labelledby=\"posDialogTitle\"><form id=\"posForm\"><div class=\"pos-head\"><h3 id=\"posDialogTitle\"></h3><button type=\"button\" class=\"pos-secondary\" id=\"posDialogClose\" aria-label=\"Закрыть\">×</button></div><div id=\"posFields\"></div><p id=\"posFormStatus\" role=\"status\"></p><button id=\"posSubmit\" type=\"submit\" class=\"pos-full\">Сохранить</button></form></dialog>";
 const $=id=>root.querySelector('#'+id);
 const node=(tag,text,cls)=>{const a=document.createElement(tag);if(text!=null)a.textContent=text;if(cls)a.className=cls;return a};
 const button=(label,fn,secondary=true)=>{const b=node('button',label,secondary?'pos-secondary':'');b.type='button';b.onclick=fn;return b};
 const money=v=>Number(v).toLocaleString('ru-RU',{maximumFractionDigits:2})+' ₽';
 const qty=v=>Number(v).toLocaleString('ru-RU',{maximumFractionDigits:3});
 const unit=v=>v==='pc'?'шт.':'мл';
 const date=v=>v?new Date(v).toLocaleString('ru-RU',{timeZone:'Europe/Moscow'}):'—';
 const names={gagarin:'GAGARIN',minina:'Perfume by Minina'},payments={cash:'Наличные',card:'Карта',sbp:'СБП'};
 const bottles=[3,5,10,20,30,50,100].map(n=>({sku:'bottle:'+n,name:'Флакон '+n+' мл',unit:'pc',price:0,kind:'bottle'}));
 const drafts=new Map(),pending=new Map();
 let workspace='cashier';
 const workspaceTabs={cashier:['sale','orders','history','shifts','cash'],warehouse:['stock','mix','purchases','weeklybuy','assortment','movements'],finance:['finance','payouts','journal']};
 let shop='gagarin',visible=false,tab='sale',state=null,ready=false,loading=false,busy=false,epoch=0,ordersEpoch=0,orderBusy=false,dialogAction=null;
 let onlineReport=null,onlineOrders=null,onlineStale=true,onlineLastSync=0,onlineStock=new Map();
 function draft(){if(!drafts.has(shop))drafts.set(shop,new Map());return drafts.get(shop)}
 function perfumeSearch(p,q,extra=''){const norm=s=>String(s??'').toLocaleLowerCase('ru').replace(/ё/g,'е').normalize('NFD').replace(/\p{M}/gu,'').replace(/[^\p{L}\p{N}]+/gu,' ').trim();const hay=norm([p.name,p.name_ru,p.search_aliases,p.brand,p.filterMeta?.brand,extra].filter(Boolean).join(' '));return norm(q).split(' ').every(t=>hay.includes(t))||hay.replace(/ /g,'').includes(norm(q).replace(/ /g,''));}
 function catalog(){return opts.products().map(p=>({sku:String(p.id),name:p.name,name_ru:p.name_ru,search_aliases:p.search_aliases,brand:p.filterMeta?.brand||'',unit:/^подарочная упаковка$/i.test(String(p.category||'').trim())?'pc':'ml',price:p.filterMeta?.sale===true&&!/^подарочная упаковка$/i.test(String(p.category||'').trim())?100:Number(p.price_per_ml)||0,photo:p.product_images?.[0]?.storage_path,active:p.is_active,kind:'catalog'}))}
 function items(){return [...catalog(),...bottles]}
 function stockFor(sku){return state?.stock?.find(s=>s.sku===sku)}
 function costFor(item){const st=stockFor(item.sku);if(!ready||!st)return null;const c=st.effective_unit_cost;return c==null?null:Number(c)}
 function empty(target,msg){target.replaceChildren(node('p',msg,'pos-empty'))}
 function status(msg,error=false){$('posStatus').textContent=msg;$('posStatus').dataset.error=String(error)}
 function formStatus(msg,error=false){$('posFormStatus').textContent=msg;$('posFormStatus').dataset.error=String(error)}
 async function rpc(action,data={},source=shop){const r=await opts.db.rpc('perfume_pos_v1',{p_shop:source,p_action:action,p_data:data});if(r.error)throw new Error(r.error.message||'Ошибка сервера');return r.data}
 function isValidState(s){return s&&Array.isArray(s.stock)&&s.summary&&Array.isArray(s.recent_sales)&&Array.isArray(s.recent_moves)&&Object.prototype.hasOwnProperty.call(s,'shift')}
 function renderCatalog(){const q=$('posQuery').value.trim().toLocaleLowerCase('ru'),list=catalog().filter(p=>p.active&&perfumeSearch(p,q));const box=$('posCatalog');box.replaceChildren();if(!list.length){empty(box,'Нет подходящих товаров');return}for(const p of list){const row=node('div',null,'pos-row'),info=node('div',null,'pos-item');if(p.photo){const img=node('img');img.src=opts.image(p.photo);img.alt='';img.loading='lazy';row.append(img)}info.append(node('strong',p.name),node('small',[p.brand,money(p.price)+' / '+unit(p.unit)].filter(Boolean).join(' · ')));const st=stockFor(p.sku);if(ready)info.append(node('small','Остаток: '+qty(st?.qty||0)+' '+unit(p.unit)));const add=button(p.unit==='ml'?'+ 10 мл':'+ 1 шт.',()=>addLine(p,p.unit==='ml'?10:1));add.disabled=busy||pending.has(shop);row.append(info,add);box.append(row)}}
 function suggestBottle(p){if(p.unit!=='ml')return null;return bottles.find(b=>Number(b.sku.split(':')[1])>=p.qty)||null}
 function addLine(p,n){if(busy||pending.has(shop))return;const existing=draft().get(p.sku);if(existing)existing.qty+=n;else draft().set(p.sku,{...p,qty:n});renderCart()}
 function renderCart(){const box=$('posCart'),rows=[...draft().values()],locked=busy||pending.has(shop),saved=pending.get(shop);if(saved){$('posAtCost').checked=!!saved.at_cost;$('posSaleComment').value=saved.comment||''}const atCost=$('posAtCost').checked;$('posCostCommentField').hidden=!atCost;$('posAtCost').disabled=locked;$('posSaleComment').disabled=locked;$('posSaleComment').required=atCost;box.replaceChildren();if(!rows.length)empty(box,'Добавьте аромат или упаковку из каталога.');let total=0,cost=0,known=true,valid=true;const currentPrices=new Map(items().map(p=>[p.sku,p]));for(const p of rows){if(!locked){const latest=currentPrices.get(p.sku);if(!latest||latest.active===false)valid=false;else p.price=latest.price}const row=node('div',null,'pos-row'),info=node('div',null,'pos-item'),controls=node('div',null,'pos-cart-controls');const c=costFor(p),st=stockFor(p.sku);const linePrice=atCost?c:p.price;const lineTotal=linePrice==null?null:Math.round((p.qty*linePrice+Number.EPSILON)*100)/100;if(lineTotal!=null)total+=lineTotal;if(c===null)known=false;else cost+=Math.round((p.qty*c+Number.EPSILON)*100)/100;if(!st||p.qty>Number(st.qty)||!(p.qty>0)||p.unit==='pc'&&!Number.isInteger(p.qty)||c===null)valid=false;info.append(node('strong',p.name),node('small',(linePrice==null?'Не рассчитана':Number(linePrice).toLocaleString('ru-RU',{maximumFractionDigits:6})+' ₽ / '+unit(p.unit))+(ready?' · остаток '+qty(st?.qty||0):'')));const minus=button('−',()=>{p.qty-=p.unit==='ml'?10:1;if(p.qty<=0)draft().delete(p.sku);renderCart()}),plus=button('+',()=>{p.qty+=p.unit==='ml'?10:1;renderCart()}),remove=button('Удалить',()=>{draft().delete(p.sku);renderCart()});const input=node('input');input.type='number';input.inputMode='decimal';input.min=p.unit==='ml'?'0.001':'1';input.step=p.unit==='ml'?'0.001':'1';input.max='1000000';input.value=String(p.qty);input.setAttribute('aria-label','Количество '+p.name);input.onchange=()=>{const v=Number(input.value);if(Number.isFinite(v)&&v>0&&v<=1000000&&(p.unit!=='pc'||Number.isInteger(v)))p.qty=Math.round(v*1000)/1000;renderCart()};for(const b of [minus,input,plus,remove])b.disabled=locked;controls.append(minus,input,plus,remove);info.append(controls);
 if(p.unit==='ml'){
  const b=suggestBottle(p);
  if(b){const available=Number(stockFor(b.sku)?.qty||0)-Number(draft().get(b.sku)?.qty||0);const hint=node('small','Подходящий флакон: '+b.name.replace('Флакон ','')+(ready&&available<1?' · нет свободного остатка':''));
   const add=button('+ Флакон',()=>addLine(b,1));add.disabled=locked||!ready||available<1;info.append(hint,add)}
  else info.append(node('small','Объём больше 100 мл — выберите несколько флаконов вручную.'));
 }
 row.append(info,node('strong',lineTotal==null?'—':money(lineTotal)));box.append(row)}
 $('posTotal').textContent=atCost&&!known?'Не рассчитана':money(saved?.at_cost?saved.expected_total:total);$('posCost').textContent=rows.length&&known?money(cost):'Не рассчитана';$('posClear').disabled=locked||!rows.length;$('posPayment').disabled=locked;
 const can=ready&&!!state?.shift&&rows.length>0&&valid&&!!$('posPayment').value&&(!atCost||!!$('posSaleComment').value.trim())&&!busy;
 $('posPay').disabled=!(can||ready&&pending.has(shop)&&!busy);$('posPay').textContent=pending.has(shop)?'Повторить подтверждение':'Завершить продажу';
 $('posPayHint').textContent=pending.has(shop)?'Предыдущий ответ не подтверждён. Повтор будет с тем же идентификатором.':!ready?'Сервер кассы не подключён. Можно собирать черновик.':!state.shift?'Сначала откройте смену.':!rows.length?'':!valid?'Проверьте остатки и себестоимость каждой позиции.':atCost&&!$('posSaleComment').value.trim()?'Заполните обязательный комментарий.':!$('posPayment').value?'Выберите способ оплаты.':'Оплата должна быть фактически получена до завершения продажи.';
 }
 let buyReport=null,buySource=null,buySeq=0,buyLoading=false,buyQuotes=new Map(),buyQuoteError='';
 const buyConcentration=35,buySpiritPrice=2.5;
 const buyRound=n=>Math.round((n+Number.EPSILON)*100)/100;
 function purchaseEstimate(p,buy){if(!(buy>0))return {purchaseQty:0,purchaseUnit:p.unit==='ml'?'мл масла':'шт.',budget:0,oilMl:0,oilG:null,spiritMl:0,spiritCost:0};if(p.unit==='pc'){const c=costFor(p);return {purchaseQty:buy,purchaseUnit:'шт.',budget:c==null||!Number.isFinite(c)||c<=0?null:buyRound(buy*c),unitPrice:c>0?c:null,oilMl:0,oilG:null,spiritMl:0,spiritCost:0,priceSource:'Учётная себестоимость за штуку'};}const link=buyQuotes.get(p.sku),q=link?.quote;const requiredOilMl=buy*buyConcentration/100,oilMl=Math.max(30,Math.ceil(requiredOilMl/10-1e-10)*10),density=q?.density_verified===true&&String(q.density_source||'').trim()&&Number.isFinite(Number(q.density_g_per_ml))&&Number(q.density_g_per_ml)>0?Number(q.density_g_per_ml):null,oilG=density===null?null:Math.round(oilMl*density*1000)/1000,finishedMl=oilMl*100/buyConcentration,spiritMl=Math.ceil((finishedMl-oilMl)*1000-1e-8)/1000,spiritCost=buyRound(spiritMl*buySpiritPrice);const price=q?.rule==='base'&&['g','ml'].includes(q.unit)&&Number.isFinite(Date.parse(q.fetched_at))&&Number.isFinite(Number(q.price))&&Number(q.price)>0&&!!link.article&&q.code===link.article?Number(q.price):null;const pricedQty=q?.unit==='ml'?oilMl:oilG,oilCost=price===null||pricedQty===null?null:buyRound(pricedQty*price);return {purchaseQty:oilMl,purchaseUnit:'мл масла',oilMl,oilG,requiredOilMl,finishedMl,spiritMl,spiritCost,oilCost,budget:oilCost===null?null:buyRound(oilCost+spiritCost),unitPrice:price,priceUnit:q?.unit||'',factory:link?.factory||'',quality:link?.quality||'',article:link?.article||'',priceDate:price===null?null:q.fetched_at,priceSource:price===null?'Цена масла или артикул не подтверждены':oilCost===null?'Цена за грамм: для бюджета нужна подтверждённая плотность масла':'Сохранённая базовая цена Aroma Euro'};}
 function purchaseTotals(rows){const buy=rows.filter(p=>p.buy>0),unknown=buy.filter(p=>p.budget==null);return {count:buy.length,unknown:unknown.length,stockUnknown:rows.filter(p=>p.stock===null).length,oil:buyRound(buy.reduce((n,p)=>n+(p.oilCost||0),0)),spirit:buyRound(buy.reduce((n,p)=>n+p.spiritCost,0)),spiritMl:buy.reduce((n,p)=>n+p.spiritMl,0),pieces:buyRound(buy.filter(p=>p.rawUnit==='pc').reduce((n,p)=>n+(p.budget||0),0)),known:buyRound(buy.reduce((n,p)=>n+(p.budget??p.spiritCost),0))};}
 function purchaseLabel(p){return qty(p.purchaseQty)+' '+p.purchaseUnit+(p.rawUnit==='ml'?' ('+qty(p.oilMl)+' мл масла → '+qty(p.finishedMl)+' мл готовых духов; потребность '+qty(p.buy)+' мл)':'');}
 function reorderRule(p){const r=buySource===shop?buyReport?.items?.find(x=>x.sku===p.sku):null;return {min:Number(r?.min_qty??(p.unit==='ml'?20:5)),target:Number(r?.target_qty??(p.unit==='ml'?100:20))}}
 function stockStatus(p){const st=stockFor(p.sku);if(!st)return 'unset';const n=Number(st.qty);return n===0?'zero':n<=reorderRule(p).min?'low':'ok'}
 function purchaseRows(){if(!ready||buySource!==shop||!buyReport)return [];const lookup=new Map(buyReport.items.map(x=>[x.sku,x]));return items().filter(p=>p.active||p.kind==='bottle'||stockFor(p.sku)).map(p=>{const r=lookup.get(p.sku),rule=reorderRule(p),stock=r?.qty==null?null:Number(r.qty),observed=Number(r?.observed_days||0),sold=Number(r?.sold||0),rate=observed>=7?sold/observed:null,cover=stock!==null&&rate>0?stock/rate:null,target=Math.max(rule.target,rate>0?Math.ceil(rate*14):0),risk=stock!==null&&(stock<=rule.min||cover!==null&&cover<=7),buy=stock===null?null:risk?Math.max(0,Math.ceil(target-stock)):0,status=stock===null?'Не внесён':stock===0?'Нет в наличии':risk?'Заканчивается':'В наличии';return {...p,unit:unit(p.unit),rawUnit:p.unit,stock,min:rule.min,target:rule.target,recommendedTarget:target,sold,observed,rate,cover,buy,status,...purchaseEstimate(p,buy)}}).sort((a,b)=>(a.stock===0?0:a.buy>0?1:a.stock===null?3:2)-(b.stock===0?0:b.buy>0?1:b.stock===null?3:2)||(a.cover??Infinity)-(b.cover??Infinity)||a.name.localeCompare(b.name,'ru'))}
 async function reorderRPC(action,data={},source=shop){const r=await opts.db.rpc('perfume_pos_reorder_v1',{p_shop:source,p_action:action,p_data:data});if(r.error)throw Error(r.error.message);return r.data}
 async function loadPurchases(){if(!visible||!ready||buyLoading)return;const seq=++buySeq,source=shop,days=Number($('posBuyDays').value);buyLoading=true;$('posBuyRefresh').disabled=true;try{const [r,quotes,articles]=await Promise.all([reorderRPC('report',{days},source),opts.db.from('aroma_supplier_links_v1').select('sku,kind,factory,quality,article,quote').eq('shop',source).then(x=>x,e=>({error:e})),opts.db.from('pos_procurement_piece_articles_v1').select('sku,article').eq('shop',source).then(x=>x,e=>({error:e}))]);if(seq!==buySeq||source!==shop||!visible)return;if(!Array.isArray(r?.items))throw Error('Некорректный ответ');buyQuotes=new Map((quotes.error?[]:quotes.data||[]).map(x=>[String(x.sku),x]));buyQuoteError=quotes.error?'Цены поставщика временно недоступны.':'';pieceArticles=new Map((articles.error?[]:articles.data||[]).map(x=>[String(x.sku),x.article]));pieceArticleError=articles.error?'Справочник артикулов недоступен.':'';weeklyBuyError='';buyReport=r;buySource=source;if(tab==='purchases')renderPurchases();if(tab==='stock')renderStock()}catch(e){if(seq===buySeq){buyReport=null;buySource=null;$('posBuyStatus').textContent='Прогноз недоступен: '+e.message;weeklyBuyError=e.message;renderPurchases()}}finally{if(seq===buySeq){buyLoading=false;$('posBuyRefresh').disabled=false;renderWeeklyBuy();if(visible&&ready&&Number($('posBuyDays').value)!==days)loadPurchases()}}}
 function purchaseSettings(p){const source=shop;dialog('Запас · '+p.name,async()=>{if(shop!==source)throw Error('Магазин изменился');const a=$('posBuyMin').value,b=$('posBuyTarget').value;if(a===''||b===''||!Number.isFinite(Number(a))||!Number.isFinite(Number(b))||Number(a)<0||Number(b)<Number(a))throw Error('Целевой запас должен быть не меньше минимума');busy=true;draw();$('posSubmit').disabled=true;try{const r=await reorderRPC('save',{sku:p.sku,min_qty:Number(a),target_qty:Number(b)},source);if(!r?.saved)throw Error('Настройки не сохранены');$('posDialog').close()}finally{busy=false;$('posSubmit').disabled=false;draw()}await loadPurchases()});if(!$('posDialog').open)return;const step=p.rawUnit==='pc'?'1':'0.001';field('Минимальный остаток, '+p.unit,'posBuyMin','number',String(p.min),step);field('Желаемый запас, '+p.unit,'posBuyTarget','number',String(p.target),step);$('posFields').append(node('p','Настройки действуют только для '+names[source]+'. При наличии статистики объём закупки учитывает также расход на 14 дней.','pos-note'))}
 function renderPurchases(){const box=$('posBuyList'),rows=purchaseRows(),buy=rows.filter(p=>p.buy>0);box.replaceChildren();for(const [id,pred] of [['posBuyOk',p=>p.status==='В наличии'],['posBuyLow',p=>p.status==='Заканчивается'],['posBuyZero',p=>p.stock===0],['posBuyUnset',p=>p.stock===null]])$(id).textContent=buySource===shop&&buyReport?String(rows.filter(pred).length):'—';$('posBuyCopy').disabled=$('posBuyExcel').disabled=!buy.length||busy;
 if(!ready||buySource!==shop||!buyReport){empty(box,'Загрузка данных закупок…');return}
 $('posBuyStatus').textContent='К закупке: '+buy.length+' поз. · по состоянию на '+buyReport.as_of+(buyReport.pending_online?' · '+buyReport.pending_online+' интернет-заказов без списания: скорость может быть занижена.':'');
 const t=purchaseTotals(rows),summary=node('section',null,'pos-card');summary.style.cssText='padding:16px;margin:12px 0';summary.append(node('h3','Прогноз бюджета закупок'),node('small',t.unknown||t.stockUnknown||buyReport.pending_online?'Известная часть бюджета · неполный расчёт':'Расчётный бюджет на пополнение'));const amount=node('strong',money(t.known));amount.style.cssText='display:block;font-size:clamp(23px,5vw,32px);margin:7px 0 12px';summary.append(amount);for(const [k,v] of [['Масло (известные цены)',money(t.oil)],['Основа · '+qty(t.spiritMl)+' мл',money(t.spirit)],['Флаконы, упаковка и прочее',money(t.pieces)]]){const row=node('div',null,'pos-cost');row.append(node('span',k),node('strong',v));summary.append(row)}summary.append(node('p','Концентрация 35%, масло округляется вверх до 10 мл, минимум 30 мл на аромат при наличии потребности; Пересчёт граммов в мл допускается только при подтверждённой плотности масла. Основа 2,50 ₽/мл рассчитана на весь округлённый объём масла. Цены масел — последняя сохранённая базовая цена; штучные товары — учётная себестоимость. Без скидок и доставки поставщика.','pos-note'));if(t.unknown||t.stockUnknown||buyReport.pending_online||buyQuoteError)summary.append(node('p',[t.unknown?'Без цены: '+t.unknown+' поз.': '',t.stockUnknown?'Без остатка: '+t.stockUnknown+' поз.': '',buyReport.pending_online?'Есть интернет-заказы без списания.':'',buyQuoteError].filter(Boolean).join(' · '),'pos-note'));box.append(summary);
 const q=$('posBuyQuery').value.trim().toLocaleLowerCase('ru'),f=$('posBuyFilter').value;
 for(const p of rows.filter(p=>perfumeSearch(p,q)&&(f==='all'||f==='buy'&&p.buy>0||f==='unset'&&p.stock===null))){const card=node('div',null,'pos-card');card.style.cssText='margin:10px 0';const head=node('div',null,'pos-head');head.append(node('strong',p.name),button('Настроить',()=>purchaseSettings(p)));card.append(head);const label=node('small',p.status);if(p.stock===0)label.style.color='var(--red,#b00020)';else if(p.status==='Заканчивается')label.style.color='#9b7127';card.append(label);
 const bar=node('div');bar.style.cssText='height:7px;background:#8882;border-radius:6px;overflow:hidden;margin:9px 0';const fill=node('div');fill.style.cssText='height:100%;border-radius:6px;background:'+(p.status==='В наличии'?'#477861':'#c29b54')+';width:'+Math.min(100,100*(p.stock||0)/Math.max(1,p.recommendedTarget))+'%';bar.append(fill);card.append(bar);
 const k=node('div',null,'pos-kpis');for(const [n,v] of [['Остаток',p.stock===null?'—':qty(p.stock)+' '+p.unit],['Расход/день',p.rate===null?'—':qty(p.rate)+' '+p.unit],['Хватит на',p.cover===null?(p.rate===0?'Нет расхода':'—'):qty(Math.floor(p.cover*10)/10)+' дн.']]){const a=node('div',n);a.append(node('strong',v));k.append(a)}card.append(k,node('small','Минимум '+qty(p.min)+' · цель '+qty(p.target)+' '+p.unit+' · наблюдение '+p.observed+' дн.'));
 if(p.observed<7)card.append(node('p','Пока недостаточно статистики для прогноза.','pos-note'));if(p.buy>0){const t=node('strong','Закупить '+purchaseLabel(p));t.style.cssText='display:block;margin-top:8px';card.append(t);if(p.rawUnit==='ml'){card.append(node('small','Основа: '+qty(p.spiritMl)+' мл · '+money(p.spiritCost)),node('small',[p.factory,p.quality,p.article].filter(Boolean).join(' · ')||'Фабрика и качество не привязаны'));}card.append(node('p',p.budget==null?'Бюджет не подтверждён: '+p.priceSource:'Прогноз: '+money(p.budget)+' · '+p.priceSource,'pos-note'));if(p.priceDate)card.append(node('small','Цена масла: '+money(p.unitPrice)+'/'+(p.priceUnit==='ml'?'мл':'г')+' · '+date(p.priceDate)))}box.append(card)}if(!box.children.length)empty(box,f==='buy'?'Нет позиций к закупке. Остатки без учёта проверяйте отдельно.':'Нет подходящих позиций');
 }
 async function copyPurchases(){const rows=purchaseRows().filter(p=>p.buy>0);if(!rows.length)return;const text='Закупки · '+names[shop]+'\n'+rows.map(p=>p.name+' — '+purchaseLabel(p)+(p.rawUnit==='ml'?' · '+[p.factory,p.quality,p.article].filter(Boolean).join(' / ')+' · основа '+qty(p.spiritMl)+' мл':'')+' · '+(p.budget==null?'цена не подтверждена':money(p.budget))).join('\n')+'\nИзвестная часть бюджета: '+money(purchaseTotals(purchaseRows()).known)+'\nОснова всего: '+qty(purchaseTotals(rows).spiritMl)+' мл';try{await navigator.clipboard.writeText(text);$('posBuyStatus').textContent='Список скопирован.'}catch{const t=node('textarea');t.value=text;$('posBuyStatus').replaceChildren(t);t.select()}}
 function exportPurchases(){const rows=purchaseRows().filter(p=>p.buy>0);if(!rows.length)return;try{window.PerfumePOSExcel.downloadPurchases(rows,shop,buyReport.days)}catch(e){$('posBuyStatus').textContent='Экспорт недоступен: '+e.message}}

 function renderStock(){
  const q=$('posStockQuery').value.trim().toLocaleLowerCase('ru'),box=$('posStockList'),filter=$('posStockFilter').value;box.replaceChildren();
  if(!ready){for(const id of ['posLowCount','posZeroCount','posUnsetCount'])$(id).textContent='—';empty(box,'Остатки не загружены: требуется подключение кассовой базы.');return}
  const all=items().filter(p=>p.active||p.kind==='bottle'||stockFor(p.sku));
  for(const [id,key] of [['posLowCount','low'],['posZeroCount','zero'],['posUnsetCount','unset']])$(id).textContent=String(all.filter(p=>stockStatus(p)===key).length);
  const list=all.filter(p=>perfumeSearch(p,q)&&(filter==='all'||filter==='bottles'&&p.kind==='bottle'||stockStatus(p)===filter));
  if(!list.length){empty(box,'Ничего не найдено');return}
  for(const p of list){const st=stockFor(p.sku),row=node('div',null,'pos-row'),info=node('div',null,'pos-item'),cost=costFor(p),ss=stockStatus(p);
   info.append(node('strong',p.name),node('small',st?'Остаток: '+qty(st.qty)+' '+unit(p.unit)+' · '+(cost===null?'Себестоимость не рассчитана':money(cost)+' / '+unit(p.unit)):'Остаток не задан'));
   if(ss==='low'||ss==='zero'){const warn=node('small',ss==='low'?'Заканчивается':'Нет в наличии');warn.style.color='var(--red,#b00020)';info.append(warn)}
   const b=button('Учёт',()=>stockDialog(p.sku));b.disabled=busy||pending.has(shop);row.append(info,b);box.append(row);
  }
 }
 const withdrawalNames={rent:'Аренда и прочее',salary:'Выплата ЗП',store:'Расходы на магазин',marketing:'Маркетинг',collection:'Инкассация из кассы',purchase:'Закупка товара и расходных материалов'};
 const expenseNames={rent:'Аренда',salary:'Зарплата',marketing:'Реклама',utilities:'Коммунальные услуги',supplies:'Хозяйственные расходы',other:'Прочее'};
 const categoryName=k=>withdrawalNames[k]||expenseNames[k]||'Категория не указана';
 const paymentName=p=>p==='bank'?'Банковский перевод':payments[p]||p;
 let reportSeq=0;
 async function expenseRateDialog(){
  const source=shop,dialog=node('dialog'),title=node('h3','Расходы за операционный день'),note=node('p','Настройка действует для '+names[source]+' с сегодняшнего дня. Прошлые дни сохраняют прежнюю сумму. День без смены — 0 ₽.','pos-note'),label=node('label','Сумма, ₽'),input=node('input'),message=node('p','Загрузка…','pos-note'),save=button('Сохранить',()=>{}),cancel=button('Закрыть',()=>dialog.close());
  input.type='number';input.min='0';input.max='100000000';input.step='0.01';input.id='posDailyExpenseAmount';label.htmlFor=input.id;save.disabled=true;
  dialog.append(title,note,label,input,message,save,cancel);root.append(dialog);dialog.addEventListener('close',()=>dialog.remove());dialog.showModal();
  try{
   const r=await opts.db.rpc('perfume_pos_expense_rate_v1',{p_shop:source,p_action:'state'});if(r.error)throw Error(r.error.message);if(!dialog.open||source!==shop)return;
   input.value=r.data.amount;message.textContent='Из кассы деньги автоматически не списываются.';save.disabled=false;
   save.onclick=async()=>{
    if(source!==shop||!dialog.open)return;const amount=Number(input.value);if(!input.value.trim()||!Number.isFinite(amount)||amount<0||amount>100000000||Math.abs(amount*100-Math.round(amount*100))>0.00001){message.textContent='Укажите сумму с точностью до копейки.';return;}
    save.disabled=true;input.disabled=true;
    try{const saved=await opts.db.rpc('perfume_pos_expense_rate_v1',{p_shop:source,p_action:'save',p_data:{amount,expected_updated_at:r.data.updated_at}});if(saved.error)throw Error(saved.error.message);dialog.close();if(source===shop){await refresh();await periodReport();}}
    catch(e){message.textContent=e.message;input.disabled=false;save.disabled=false;}
   };
  }catch(e){message.textContent=e.message;}
 }
 function renderFinance(){
  const target=$('posExpenseHistory');if(!ready){empty(target,'Расходы недоступны');return}target.replaceChildren();
  const withdrawals=(state.recent_cash||[]).filter(c=>Number(c.delta)<0&&['rent','salary','store','marketing'].includes(c.withdrawal_category)&&!c.already_accounted).map(c=>({...c,category:c.withdrawal_category,payment:'cash',amount:-Number(c.delta)}));
  for(const e of [...(state.recent_expenses||[]),...withdrawals].sort((a,b)=>Date.parse(b.created_at)-Date.parse(a.created_at)).slice(0,100)){const row=node('div',null,'pos-row'),info=node('div',null,'pos-item');info.append(node('strong',categoryName(e.category)),node('small',date(e.created_at)+' · '+paymentName(e.payment)+' · '+e.reason));row.append(info,node('strong',money(e.amount)));target.append(row)}
  if(!target.children.length)empty(target,'Расходов пока нет.');
  $('posExpenseAdd').disabled=!ready||busy||pending.has(shop);
  if(!$('posExpenseRate')){const b=button('Расходы за операционный день',expenseRateDialog);b.id='posExpenseRate';$('posExpenseAdd').after(b);}
  $('posExpenseRate').disabled=!ready||busy||pending.has(shop);
 }
 function moscowDay(){const a=Object.fromEntries(new Intl.DateTimeFormat('en-CA',{timeZone:'Europe/Moscow',year:'numeric',month:'2-digit',day:'2-digit'}).formatToParts(new Date()).map(x=>[x.type,x.value]));return a.year+'-'+a.month+'-'+a.day}
 function reportDates(){const today=moscowDay();$('posReportFrom').max=$('posReportTo').max=today;if(!$('posReportFrom').value)$('posReportFrom').value=today.slice(0,8)+'01';if(!$('posReportTo').value)$('posReportTo').value=today;}


 function financeDashboard(target,d,source,from,to,seq){
  const n=x=>Number(x||0),rev=n(d.retail.total)+n(d.online.total),cost=n(d.retail.cost)+n(d.online_product_cost),expense=n(d.expenses)+n(d.online.delivery_cost),incomplete=n(d.online_cost_missing)+n(d.online.delivery_missing)+n(d.unknown_day);
  const grid=node('div');grid.style.cssText='display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:10px;margin:12px 0';
  for(const [label,value] of [['Выручка',money(rev)],['Валовая прибыль',n(d.online_cost_missing)||n(d.unknown_day)?'—':money(rev-cost)],['Фиксированные расходы',money(d.fixed_expenses)],['Чистая прибыль',d.net_profit==null?'—':money(d.net_profit)]]){const c=node('div');c.style.cssText='border:1px solid #8885;border-radius:12px;padding:12px;min-width:0';const v=node('strong',value);v.style.cssText='display:block;font-size:clamp(17px,4vw,25px);overflow-wrap:anywhere;margin-top:8px';c.append(node('small',label),v);grid.append(c)}target.append(grid);
  target.append(node('p','Чистая прибыль = выручка − себестоимость (включая доставку интернет-заказов) − расходы за операционные дни. Базовая сумма — 5 500 ₽; она настраивается отдельно для магазина. Каждый день со сменой учитывается один раз. Фактические расходы показаны справочно, без повторного вычета.','pos-note'));
  if(incomplete)target.append(node('p','Результат недоступен до уточнения себестоимости, доставки и дат завершения заказов.','pos-note'));
  const trend=node('div');target.append(node('h3','Динамика финансов'),trend);
  const bars=(title,rows)=>{target.append(node('h3',title));const max=Math.max(1,...rows.map(x=>Math.abs(x[1])));for(const [label,value] of rows){const row=node('div');row.style.margin='9px 0';const head=node('div',null,'pos-cost');head.append(node('span',label),node('strong',money(value)));const track=node('div');track.style.cssText='height:7px;border-radius:5px;background:#8882;overflow:hidden';const b=node('div');b.style.cssText='height:100%;background:'+(value<0?'#b76a65':'#b89a58')+';width:'+Math.abs(value)/max*100+'%';track.append(b);row.append(head,track);target.append(row)}};
  bars('Каналы продаж',[['Розница',n(d.retail.total)],['Интернет',n(d.online.total)]]);
  bars('Способы оплаты',[['Наличные',n(d.retail.cash)+n(d.online.cash)],['СБП',n(d.retail.sbp)+n(d.online.sbp)],['Не указано',n(d.online.unclassified)]]);
  bars('Структура расходов',[['Себестоимость (известная)',cost],['Доставка (известная)',n(d.online.delivery_cost)],['Расходы за операционные дни',n(d.fixed_expenses)]]);
  empty(trend,'Загрузка графика…');
  opts.db.rpc('perfume_pos_finance_trend_v1',{p_shop:source,p_from:from,p_to:to}).then(r=>{
   if(seq!==reportSeq||source!==shop||!visible)return;if(r.error)throw Error(r.error.message);const days=r.data||[];trend.replaceChildren();
   const select=node('select');select.setAttribute('aria-label','Показатель графика');for(const [key,label] of [['revenue','Выручка'],['cost','Известная себестоимость'],['fixed_expenses','Фиксированные расходы'],['net_profit','Чистая прибыль']]){const o=node('option',label);o.value=key;select.append(o)}trend.append(select);const plot=node('div');trend.append(plot);
   function draw(){plot.replaceChildren();const key=select.value,vals=days.map(x=>x[key]),max=Math.max(1,...vals.filter(v=>v!=null).map(v=>Math.abs(Number(v))));const chart=node('div');chart.style.cssText='display:flex;align-items:stretch;gap:2px;height:140px;margin:12px 0';for(const [i,v] of vals.entries()){const col=node('div');col.style.cssText='flex:1;min-width:0;display:flex;flex-direction:column;justify-content:center;position:relative';const up=node('div'),down=node('div');up.style.cssText='height:50%;display:flex;align-items:flex-end;border-bottom:1px solid #8885';down.style.cssText='height:50%;display:flex;align-items:flex-start';if(v!=null&&Number(v)!==0){const bar=node('div');bar.style.cssText='width:100%;height:'+Math.abs(Number(v))/max*100+'%;background:'+(Number(v)<0?'#b76a65':'#b89a58')+';border-radius:3px';(Number(v)<0?down:up).append(bar)}col.title=days[i].day+' · '+(v==null?'нет данных':money(v));col.append(up,down);chart.append(col)}plot.append(chart,node('small',from+' — '+to+' · максимум '+money(max)));if(vals.some(v=>v==null))plot.append(node('p','Пропуски — дни с неполными данными.','pos-note'))}select.onchange=draw;draw();
  }).catch(e=>{if(seq===reportSeq)empty(trend,'График недоступен: '+e.message)});
 }
 function analyticsPanel(target,source,from,to,seq){
  const panel=node('section');panel.style.cssText='margin-top:24px;padding-top:18px;border-top:1px solid #8885';target.append(panel);
  panel.append(node('h3','Аналитика ароматов'));
  const controls=node('div');controls.style.cssText='display:flex;flex-wrap:wrap;gap:8px;align-items:center;margin:12px 0';
  const channel=node('select'),metric=node('select');
  for(const [v,t] of [['all','Все продажи'],['retail','Розница'],['online','Интернет']]){const o=node('option',t);o.value=v;channel.append(o)}
  for(const [v,t] of [['ml','По объёму'],['revenue','По выручке'],['profit','По валовой прибыли']]){const o=node('option',t);o.value=v;metric.append(o)}
  channel.setAttribute('aria-label','Канал продаж');metric.setAttribute('aria-label','Рейтинг ароматов');controls.append(channel,metric);
  const own=node('input');own.type='checkbox';own.style.width='18px';const label=node('label');label.style.cssText='display:flex;align-items:center;gap:6px';label.append(own,document.createTextNode('Включать покупки по себестоимости'));controls.append(label);panel.append(controls);
  const content=node('div');panel.append(content);let data=null,request=0;
  function drawAnalytics(){
   if(!data)return;content.replaceChildren();const rows=data.items||[],sum=rows.reduce((a,x)=>a+Number(x.ml),0);
   const cards=node('div');cards.style.cssText='display:grid;grid-template-columns:repeat(auto-fit,minmax(125px,1fr));gap:10px;margin:12px 0';
   for(const [name,value] of [['Продано, нетто',qty(sum)+' мл'],['Ароматов в отчёте',String(rows.length)],['Розница',qty(rows.reduce((a,x)=>a+Number(x.retail_ml),0))+' мл'],['Интернет',qty(rows.reduce((a,x)=>a+Number(x.online_ml),0))+' мл']]){const c=node('div');c.style.cssText='border:1px solid #8885;border-radius:12px;padding:12px;display:grid;gap:6px';const v=node('strong',value);v.style.fontSize='22px';c.append(node('small',name),v);cards.append(c)}content.append(cards);
   if(data.online_revenue_missing||data.missing_cost||data.pending_online)content.append(node('p','Интернет: точная выручка по позициям пока недоступна; неизвестные показатели обозначены «—». Заказы без списания: '+data.pending_online+'.','pos-note'));
   const days=data.days||[];if(days.length){content.append(node('h3','Динамика объёма · мл'));const chart=node('div');chart.style.cssText='display:flex;align-items:center;gap:2px;height:110px;border-bottom:1px solid #8885';const max=Math.max(1,...days.map(d=>Math.abs(Number(d.ml))));for(const d of days){const b=node('div');b.style.cssText='flex:1;min-width:0;height:'+Math.max(1,Math.abs(Number(d.ml))/max*48)+'%;background:'+(Number(d.ml)<0?'#b76a65':'#b89a58')+';border-radius:3px;align-self:'+(Number(d.ml)<0?'flex-end':'center');b.title=d.day+' · '+qty(d.ml)+' мл';chart.append(b)}content.append(chart,node('small',from+' — '+to))}
   content.append(node('h3','Рейтинг ароматов'));const key=metric.value;const ranked=rows.filter(x=>x[key]!=null).sort((a,b)=>Number(b[key])-Number(a[key]));const max=Math.max(1,...ranked.slice(0,10).map(x=>Math.abs(Number(x[key]))));if(!ranked.length)content.append(node('p','Нет данных для выбранного показателя.','pos-note'));
   for(const [idx,x] of ranked.slice(0,10).entries()){const line=node('div');line.style.cssText='margin:12px 0';const top=node('div',null,'pos-cost');top.append(node('span',(idx+1)+'. '+x.name),node('strong',key==='ml'?qty(x.ml)+' мл':money(x[key])));const track=node('div');track.style.cssText='height:7px;background:#8882;border-radius:5px;overflow:hidden';const bar=node('div');bar.style.cssText='height:100%;border-radius:5px;background:'+(Number(x[key])<0?'#b76a65':'#b89a58')+';width:'+Math.abs(Number(x[key]))/max*100+'%';track.append(bar);line.append(top,track);content.append(line)}
   const details=node('details');details.append(node('summary','Все ароматы · '+rows.length));for(const x of rows){const row=node('div');row.style.cssText='padding:12px 0;border-bottom:1px solid #8883';row.append(node('strong',x.name),node('p',qty(x.ml)+' мл · розница '+qty(x.retail_ml)+' · интернет '+qty(x.online_ml),'pos-note'));for(const [k,v] of [['Выручка',x.revenue],['Себестоимость',x.cost],['Валовая прибыль',x.profit]]){const r=node('div',null,'pos-cost');r.append(node('span',k),node('strong',v==null?'—':money(v)));row.append(r)}const m=node('div',null,'pos-cost');m.append(node('span','Маржинальность'),node('strong',x.profit==null||Number(x.revenue)<=0?'—':(100*Number(x.profit)/Number(x.revenue)).toFixed(1)+'%'));row.append(m);details.append(row)}content.append(details);
  }
  async function load(){const token=++request;empty(content,'Загрузка аналитики…');try{const r=await opts.db.rpc('perfume_pos_analytics_v1',{p_shop:source,p_from:from,p_to:to,p_channel:channel.value,p_include_own:own.checked});if(token!==request||seq!==reportSeq||source!==shop||!visible)return;if(r.error)throw Error(r.error.message);data=r.data;drawAnalytics()}catch(e){if(token===request)empty(content,'Аналитика недоступна: '+e.message)}}
  channel.onchange=load;own.onchange=load;metric.onchange=drawAnalytics;load();
 }
 async function exportExcel(){
  const source=shop,from=$('posReportFrom').value,to=$('posReportTo').value,btn=$('posExcelExport'),msg=$('posExcelStatus');
  if(!from||!to||from>to||to>moscowDay()||(Date.parse(to)-Date.parse(from))/86400000>365){msg.textContent='Выберите корректный период до 366 дней.';return}
  btn.disabled=true;msg.textContent='Подготовка Excel…';
  try{const r=await opts.db.rpc('perfume_pos_export_v1',{p_shop:source,p_from:from,p_to:to});if(source!==shop||!visible)return;if(r.error)throw Error(r.error.message);if(!window.PerfumePOSExcel)throw Error('Модуль Excel не загрузился. Обновите страницу.');window.PerfumePOSExcel.download(r.data,source,from,to);msg.textContent='Файл сформирован. Проверьте загрузки или меню сохранения.'}
  catch(e){if(source===shop&&visible)msg.textContent='Не удалось сформировать Excel: '+e.message}
  finally{btn.disabled=false}
 }
 async function periodReport(){
  const source=shop,seq=++reportSeq,target=$('posPeriodReport'),from=$('posReportFrom').value,to=$('posReportTo').value;
  empty(target,'Загрузка отчёта…');$('posReportRun').disabled=true;
  try{
   const r=await opts.db.rpc('perfume_pos_report_v1',{p_shop:source,p_from:from,p_to:to});
   if(seq!==reportSeq||source!==shop||!visible)return;
   if(r.error)throw Error(r.error.message);const d=r.data;if(!d?.retail||!d?.online)throw Error('Некорректный отчёт');
   target.replaceChildren();const n=x=>Number(x||0),total=n(d.retail.total)+n(d.online.total);
   financeDashboard(target,d,source,from,to,seq);
   const lines=[['Продажи магазина за вычетом возвратов',money(d.retail.total)],['Интернет-заказы',money(d.online.total)],['Общая выручка',money(total)],['Возвраты магазина (уже вычтены)',money(d.retail.refund_total)],['Наличные от продаж (нетто)',money(n(d.retail.cash)+n(d.online.cash))],['СБП (нетто)',money(n(d.retail.sbp)+n(d.online.sbp))],['Оплата не указана',money(d.online.unclassified)],['Себестоимость магазина',money(d.retail.cost)],['Известная себестоимость товаров интернет-заказов',money(d.online_product_cost||0)],['Доставка заказов',money(d.online.delivery_cost)],['Фактические расходы (справочно)',money(d.expenses)],['Фиксированные расходы за период',money(d.fixed_expenses)],['Чистая прибыль',d.net_profit==null?'—':money(d.net_profit)]];
   for(const [k,v] of lines){const row=node('div',null,'pos-cost');row.append(node('span',k),node('strong',v));target.append(row)}
   if(n(d.online_cost_missing)>0||n(d.online.delivery_missing)>0)target.append(node('p','Чистая прибыль недоступна: есть неизвестная себестоимость или доставка. Заказы с неполной себестоимостью: '+n(d.online_cost_missing)+'; без списания: '+n(d.online_stock_pending)+'.','pos-note'));
   if(n(d.unknown_day)>0)target.append(node('p','Заказы без даты завершения не включены: '+d.unknown_day,'pos-note'));
   for(const e of d.expense_categories||[]){const row=node('div',null,'pos-cost');row.append(node('span',categoryName(e.category)),node('strong',money(e.total)));target.append(row)}
   if(d.withdrawal_categories?.length){target.append(node('h3','Изъятия наличных по категориям'));for(const w of d.withdrawal_categories){const row=node('div',null,'pos-cost');row.append(node('span',categoryName(w.category)),node('strong',money(w.total)));target.append(row)}target.append(node('p','Инкассация и закупка отражаются как движение денег, а не повторный расход в расчёте прибыли.','pos-note'));}
   analyticsPanel(target,source,from,to,seq);
  }catch(e){if(seq===reportSeq&&source===shop)empty(target,'Не удалось получить отчёт: '+e.message)}
  finally{if(seq===reportSeq)$('posReportRun').disabled=false}
 }
 function expenseDialog(){
  let request=null;const sh=state?.shift;
  dialog('Расход магазина',async()=>{
   const raw=$('posExpenseAmount').value,amount=Number(raw),reason=$('posExpenseReason').value.trim(),payment=$('posExpensePayment').value,category=$('posExpenseCategory').value;
   if(!raw||!Number.isFinite(amount)||amount<=0||!reason||!payment||!category)throw Error('Заполните все поля');
   if(payment==='cash')throw Error('Расход наличными оформите через Изъять в кассе');
   const payload={shift_id:sh?.id||null,amount,reason,payment,category},fingerprint=JSON.stringify(payload);
   if(request?.fingerprint!==fingerprint)request={fingerprint,id:crypto.randomUUID()};
   payload.request_id=request.id;
   const r=await write('expense',payload);if(!r.saved)throw Error('Нет подтверждения');$('posDialog').close();await refresh();await periodReport();status('Расход сохранён.');
  });if(!$('posDialog').open)return;
  selectField('Категория','posExpenseCategory',Object.entries(expenseNames));
  const amount=field('Сумма, ₽','posExpenseAmount','number','','0.01');amount.min='0.01';
  const pm=selectField('Способ оплаты','posExpensePayment',[['','Выберите способ'],['sbp','СБП'],['bank','Банковский перевод']]);pm.required=true;
  field('Причина / документ','posExpenseReason','text','').maxLength=220;
  $('posFields').append(node('p','Расход наличными оформите через «Изъять» в кассе. Доставку интернет-заказов указывайте в самом заказе, закупку товаров — через приход склада. Не дублируйте расходы.','pos-note'));
 }
 async function refundDialog(sale){
  if(!ready||busy||pending.has(shop)||!state.shift)return;
  const source=shop;let detail=null,request=null;
  dialog('Возврат чека '+(sale.receipt_no||''),async()=>{
   if(!detail)throw Error('Дождитесь загрузки чека');
   const reason=$('posRefundReason').value.trim();if(!reason)throw Error('Укажите причину возврата');
   if(!confirm('Подтвердите фактический возврат покупателю '+money(detail.total)+' способом «'+paymentName(detail.payment)+'».'))return;
   const restock=[...$('posFields').querySelectorAll('input[data-refund-sku]:checked')].map(e=>e.dataset.refundSku).sort();
   const payload={sale_id:detail.id,shift_id:state.shift.id,reason,restock},fingerprint=JSON.stringify(payload);
   if(request?.fingerprint!==fingerprint)request={fingerprint,id:crypto.randomUUID()};
   payload.request_id=request.id;
   const r=await write('refund',payload);if(!r.saved)throw Error('Возврат не подтверждён');$('posDialog').close();await refresh();status('Возврат проведён.');
  });if(!$('posDialog').open)return;
  $('posSubmit').disabled=true; $('posFields').append(node('p','Загрузка чека…'));
  try{
   detail=await rpc('sale_detail',{sale_id:sale.id},source);
   if(!visible||shop!==source||!$('posDialog').open)return;
   if(detail.refunded)throw Error('Чек уже возвращён');
   $('posFields').replaceChildren();$('posFields').append(node('p',(detail.receipt_no||'')+' · Полный возврат: '+money(detail.total)+' · '+paymentName(detail.payment),'pos-note'));
   $('posFields').append(node('p','Отметьте только пригодные к повторной продаже позиции. По умолчанию ничего не возвращается на склад.','pos-note'));
   for(const l of detail.lines){const label=node('label');label.style.cssText='display:flex;align-items:center;gap:8px';const cb=node('input');cb.type='checkbox';cb.dataset.refundSku=l.sku;cb.style.width='18px';label.append(cb,document.createTextNode(l.name+' · '+qty(l.qty)+' '+unit(l.unit)));$('posFields').append(label)}
   field('Причина возврата','posRefundReason','text','').maxLength=220;
   $('posSubmit').disabled=false;
  }catch(e){if($('posDialog').open){$('posFields').replaceChildren();formStatus(e.message,true)}}
 }
 function renderHistory(){const box=$('posHistory'),moves=$('posMoves');if(!ready){empty(box,'История недоступна');empty(moves,'История недоступна');return}box.replaceChildren();moves.replaceChildren();for(const s of state.recent_sales){const row=node('div',null,'pos-row'),i=node('div',null,'pos-item');i.append(node('strong',(s.receipt_no||'Чек без номера')+' · '+date(s.created_at)+' · '+(payments[s.payment]||s.payment)),node('small','Себестоимость '+money(s.cost)+' · валовая прибыль '+money(Number(s.total)-Number(s.cost))));row.append(i,node('strong',money(s.total)));if(s.at_cost)i.append(node('small','По себестоимости · '+(s.sale_comment||'')));if(s.refunded)i.append(node('small','Возврат оформлен'));else{const b=button('Возврат',()=>refundDialog(s));b.disabled=busy||!state.shift||pending.has(shop);i.append(b)}box.append(row)}if(!box.children.length)empty(box,'Продаж пока нет.');for(const m of state.recent_moves){const row=node('div',null,'pos-row'),i=node('div',null,'pos-item');i.append(node('strong',stockFor(m.sku)?.name||m.sku),node('small',date(m.created_at)+' · '+m.reason));row.append(i,node('strong',(Number(m.delta)>0?'+':'')+qty(m.delta)));moves.append(row)}if(!moves.children.length)empty(moves,'Движений пока нет.');const refunds=$('posRefundHistory');refunds.replaceChildren();for(const f of state.recent_refunds||[]){const row=node('div',null,'pos-row'),info=node('div',null,'pos-item');info.append(node('strong',(f.receipt_no||'Чек')+' · '+date(f.created_at)+' · '+paymentName(f.payment)),node('small',f.reason));row.append(info,node('strong','− '+money(f.amount)));refunds.append(row)}if(!refunds.children.length)empty(refunds,'Возвратов пока нет.')}
 function renderShifts(){
  const shifts=$('posShiftJournal'),cash=$('posCashJournal');
  if(!ready){empty(shifts,'Журнал недоступен');empty(cash,'Журнал недоступен');return}
  shifts.replaceChildren();cash.replaceChildren();
  for(const sh of state.recent_shifts||[]){
   const d=node('details'),diff=Number(sh.closing_cash)-Number(sh.expected_cash),r=sh.close_report;
   d.append(node('summary',(sh.operating_day?sh.operating_day.split('-').reverse().join('.'):date(sh.closed_at))+' · '+(diff===0?'Без расхождений':diff<0?'Недостача '+money(-diff):'Излишек '+money(diff))));
   const lines=[['Открыта',date(sh.opened_at)],['Размен',money(sh.opening_cash)],['Ожидалось',money(sh.expected_cash)],['Фактически',money(sh.closing_cash)]];
   if(r){lines.push(['Продажи магазина',money(r.retail.total)],['Интернет-заказы',money(r.online.total)],['Общая выручка',money(Number(r.retail.total)+Number(r.online.total))],['Наличные от продаж',money(Number(r.retail.cash)+Number(r.online.cash))],['СБП',money(Number(r.retail.sbp)+Number(r.online.sbp))],['Внесено',money(r.cash_in)],['Изъято',money(r.cash_out)],['Расходы на доставку',money(r.online.delivery_cost||0)],['Возвраты магазина (уже вычтены)',money(r.retail.refund_total||0)],['Прочие расходы',money(r.expenses||0)]);for(const w of r.withdrawal_categories||[])lines.push(['Изъятие: '+categoryName(w.category),money(w.total)])}
   for(const [k,v] of lines){const row=node('div',null,'pos-cost');row.append(node('span',k),node('strong',v));d.append(row)}
   if(!r)d.append(node('p','Подробная сводка не сохранена: смена закрыта до обновления.','pos-note'));
   shifts.append(d);
  }
  if(!shifts.children.length)empty(shifts,'Закрытых смен пока нет.');
  for(const c of state.recent_cash||[]){const row=node('div',null,'pos-row'),info=node('div',null,'pos-item');info.append(node('strong',Number(c.delta)>0?'Внесение':'Изъятие · '+categoryName(c.withdrawal_category)),node('small',date(c.created_at)+' · '+c.reason+(c.already_accounted?' · доставка учтена в заказе':'')));row.append(info,node('strong',(Number(c.delta)>0?'+':'−')+money(Math.abs(Number(c.delta)))));cash.append(row)}
  if(!cash.children.length)empty(cash,'Движений наличных пока нет.');
 }
 function draw(){drawWeeklyPayout();drawWeeklyBuyNotice();renderWeeklyBuy();const mc=ready?state?.main_cash:null;for(const [id,key] of [['posMainTotal','total'],['posMainCashValue','cash'],['posMainSbp','sbp']])$(id).textContent=mc?.[key]==null?'—':money(mc[key]);$('posMainNote').textContent=!mc?'Расчётный остаток недоступен.':(mc.cash_basis==='open_shift'?'Наличные по открытой смене. ':mc.cash_basis==='last_closed'?'Наличные по последнему закрытию. ':'Начальный остаток. ')+'СБП — накопленный учёт, не баланс банковского счёта.'+(mc.unclassified_online?' Заказы без оплаты: '+mc.unclassified_online+'.':'');const sh=ready?state.shift:null,sm=ready?state.summary:null,os=ready?state.online_shift:null,ca=ready?state.cash_account:null;$('posStore').textContent=names[shop];$('posShiftState').textContent=!ready?'Состояние смены неизвестно':sh?'Смена открыта':'Смена закрыта';$('posShiftTime').textContent=sh?'Операционный день '+(sh.operating_day||moscowDay()).split('-').reverse().join('.')+(sh.operating_day&&sh.operating_day!==moscowDay()?' · задним числом':''):'';$('posShiftAction').textContent=sh?'Закрыть день':'Открыть день';$('posShiftAction').disabled=!ready||busy||pending.has(shop);$('posExpectedCash').textContent=ca?money(ca.expected):'—';$('posOpeningCash').textContent=sh?money(sh.opening_cash):'—';$('posCashIn').textContent=ca?money(ca.in):'—';$('posCashOut').textContent=ca?money(ca.out):'—';$('posCashRefund').textContent=ca?money(ca.refunds||0):'—';$('posCashExpense').textContent=ca?money(ca.expenses||0):'—';$('posCashInBtn').disabled=$('posCashOutBtn').disabled=!ready||!sh||busy||pending.has(shop)||!ca;$('posStockAdd').disabled=$('posInventoryStart').disabled=$('posInventoryHistory').disabled=!ready||busy||pending.has(shop);$('posRevenue').textContent=sm?money(Number(sm.total)+Number(os?.total||0)):'—';$('posSales').textContent=sm?String(Number(sm.count)+Number(os?.count||0)):'—';$('posCash').textContent=sm?money(Number(sm.cash)+Number(os?.cash||0)):'—';$('posProfit').textContent=sm?(!onlineStale&&onlineReport?.day===(state.shift?.operating_day||moscowDay())&&onlineReport.net_profit!=null?money(onlineReport.net_profit):'—'):'—';$('posRefresh').disabled=loading||busy;for(const b of $('posBottles').children)b.disabled=busy||pending.has(shop);renderCatalog();renderCart();if(tab==='stock')renderStock();if(tab==='purchases')renderPurchases();if(tab==='history'||tab==='movements')renderHistory();if(tab==='shifts')renderShifts();if(tab==='finance')renderFinance()}
 async function refresh(){if(!visible||loading||busy)return;const seq=++epoch,source=shop;loading=true;$('posRefresh').disabled=true;try{const next=await rpc('state',{},source);if(seq!==epoch||!visible||shop!==source)return;if(!isValidState(next))throw Error('Неожиданный ответ кассы');state=next;ready=true;status('Кассовая база подключена. Внутренний учёт, без фискализации.')}catch(e){if(seq===epoch&&visible){state=null;ready=false;status('Кассовая база недоступна. Черновики и каталог работают, финансовые операции заблокированы.',true)}}finally{if(seq===epoch){loading=false;if(visible){draw();if(tab==='shifts'&&!$('posEditDay').value){$('posEditDay').value=state?.shift?.operating_day||moscowDay();loadDayEditor()}else if(tab==='shifts'&&$('posDayRecords').textContent==='Дождитесь подключения кассы.')loadDayEditor();fetchOrders();loadPurchases();if(tab==='assortment'&&(!assortData||assortSource!==shop))loadAssortment();if(tab==='journal'&&journalSource!==shop&&!journalLoading){journalDates();loadJournal()}}}}}

 function renderOnline(){
  const r=onlineReport,ok=r&&r.retail&&r.online;
  $('posDay').textContent=ok?String(r.day).split('-').reverse().join('.')+' · МСК':'—';
  $('posDayRetail').textContent=ok?money(r.retail.total):'—';
  $('posDayOnline').textContent=ok?money(r.online.total):'—';
  $('posDayTotal').textContent=ok?money(Number(r.retail.total)+Number(r.online.total)):'—';
  $('posDayCount').textContent=ok?String(Number(r.retail.count)+Number(r.online.count)):'—';
  $('posDayRetailCount').textContent=ok?r.retail.count+' чеков':'';
  $('posDayOnlineCount').textContent=ok?r.online.count+' выполнено':'';
  $('posDayCash').textContent=ok?money(Number(r.retail.cash||0)+Number(r.online.cash||0)):'—';
  $('posDaySbp').textContent=ok?money(Number(r.retail.sbp||0)+Number(r.online.sbp||0)):'—';
  $('posDayUnclassified').textContent=ok?money(r.online.unclassified||0):'—';
  $('posDayDelivery').textContent=ok?money(r.online.delivery_cost||0):'—';
  $('posDayAfterDelivery').textContent=ok&&!Number(r.online.delivery_missing)?money(Number(r.online.total)-Number(r.online.delivery_cost||0)):'—';
  $('posDayOnlineCost').textContent=ok?money(r.online_product_cost||0):'—';
  $('posDayRefund').textContent=ok?money(r.retail.refund_total||0):'—';$('posDayExpense').textContent=ok?money(r.expenses||0):'—';$('posDayFixed').textContent=ok?money(r.fixed_expenses):'—';$('posDayNet').textContent=ok&&r.net_profit!=null?money(r.net_profit):'—';
  let msg=onlineStale?'CRM не синхронизирована. '+(ok?'Показаны последние подтверждённые данные.':'Итоги пока недоступны.'):'Синхронизация CRM · '+date(onlineLastSync)+'.';
  if(ok&&Number(r.unknown_day)>0)msg+=' Без подтверждённой даты завершения: '+r.unknown_day+' (не включены в дневную выручку).';
  if(ok&&Number(r.online.delivery_missing)>0)msg+=' Доставка не заполнена: '+r.online.delivery_missing+'.';
  if(ok&&Number(r.online.unclassified_count)>0)msg+=' Не указана оплата: '+r.online.unclassified_count+'.';
  if(ok&&Number(r.online.unallocated_cash)>0)msg+=' Наличные без привязки к смене: '+money(r.online.unallocated_cash)+'.';
  if(ok&&Number(r.online_stock_pending)>0)msg+=' Ожидают складского списания: '+r.online_stock_pending+'.';
  if(ok&&Number(r.online_cost_missing)>0)msg+=' Заказы с неполной себестоимостью: '+r.online_cost_missing+'.';
  $('posProfit').textContent=ok&&!onlineStale&&r.day===moscowDay()&&r.net_profit!=null?money(r.net_profit):'—';
  $('posDayStatus').textContent=msg;
 }
 async function onlineStockRPC(action,data={},source=shop){
  const r=await opts.db.rpc('perfume_pos_online_stock_v1',{p_shop:source,p_action:action,p_data:data});
  if(r.error)throw Error(r.error.message);return r.data;
 }

 function incomingOrderLines(o){
  if(!Array.isArray(o.items)||!o.items.length)return null;
  const lookup=new Map(catalog().map(p=>[p.sku,p])),out=new Map();
  for(const l of o.items){
   const sku=String(l.id||''),n=Number(l.qty),p=lookup.get(sku);
   if(!p||!Number.isFinite(n)||n<=0||n>1000000||Math.abs(n*1000-Math.round(n*1000))>0.00001||p.unit==='pc'&&!Number.isInteger(n))return null;
   out.set(sku,(out.get(sku)||0)+n);
  }
  return out;
 }
 function compositionDialog(o,manifest,entry){
  const source=shop,available=items(),lookup=new Map(available.map(p=>[p.sku,p])),incoming=incomingOrderLines(o),selected=new Map();
  const posted=!!manifest?.posted_at;
  if(manifest)for(const l of manifest.lines||[])selected.set(l.sku,Number(l.qty));
  else if(incoming)for(const [sku,n] of incoming)selected.set(sku,n);
  const fixed=!!incoming&&!posted;
  const sampleCount=incoming?(o.items||[]).filter(l=>Number(l.qty)===3&&lookup.get(String(l.id||''))?.unit==='ml').length:0;
  const giftCount=incoming?(o.items||[]).filter(l=>Number(l.qty)===5&&lookup.get(String(l.id||''))?.unit==='ml').length:0;
  if(fixed&&sampleCount>0)selected.set('bottle:3',Math.max(sampleCount,Number(selected.get('bottle:3')||0)));
  if(fixed&&giftCount>0)selected.set('bottle:5',Math.max(giftCount,Number(selected.get('bottle:5')||0)));
  // Preserve the actual structured order; only bottles are added manually.
  if(fixed){for(const sku of [...selected.keys()])if(!sku.startsWith('bottle:'))selected.delete(sku);for(const [sku,n] of incoming)selected.set(sku,n)}
  dialog('Чек '+(entry?.receipt_no||'интернет-заказа'),async()=>{
   const payment=$('posCheckPayment').value,raw=$('posCheckDelivery').value,delivery=Number(raw);
   if(!['cash','sbp'].includes(payment))throw Error('Выберите способ оплаты');
   if(raw===''||!Number.isFinite(delivery)||delivery<0||Math.abs(delivery*100-Math.round(delivery*100))>0.00001)throw Error('Введите стоимость доставки или 0');
   if(!posted&&(!selected.size||![...selected].some(([sku,n])=>!sku.startsWith('bottle:')&&n>0)||[...selected].some(([sku,n])=>!Number.isFinite(n)||n<=0)))throw Error('Проверьте состав чека');
   if(!posted&&sampleCount>0&&Number(selected.get('bottle:3')||0)<sampleCount)throw Error('На каждый пробник нужен флакон 3 мл.');
   if(!posted&&giftCount>0&&Number(selected.get('bottle:5')||0)<giftCount)throw Error('На каждый комплимент нужен флакон 5 мл.');
   if(!posted&&!$('posCheckVerified').checked)throw Error('Подтвердите фактическую комплектацию');
   busy=true;$('posSubmit').disabled=true;draw();
   try{
    if(payment!==entry?.payment)await opts.savePayment(o,payment,source);
    if(entry?.delivery_cost==null||Number(entry.delivery_cost)!==delivery)await opts.saveDelivery(o,delivery,source);
    let r=null;
    if(!posted){r=await onlineStockRPC('save',{id:String(o.id),lines:[...selected].map(([sku,qty])=>({sku,qty}))},source);if(!r?.saved)throw Error('Состав не подтверждён')}
    $('posDialog').close();status(r?.error?'Чек сохранён. Списание ожидает: '+r.error:'Чек сохранён.',!!r?.error);
   }finally{busy=false;$('posSubmit').disabled=false;draw()}
   ordersEpoch++;orderBusy=false;await refresh();await fetchOrders();
  });if(!$('posDialog').open)return;
  $('posFields').append(node('p','Сумма заказа: '+money(o.amount),'pos-note'));
  if(sampleCount) $('posFields').append(node('p','Пробники: '+sampleCount+' × 3 мл. Флаконы 3 мл добавлены в комплектацию.','pos-note'));
  if(giftCount) $('posFields').append(node('p','Комплимент: '+giftCount+' × 5 мл. Флакон 5 мл добавлен в комплектацию; себестоимость списывается полностью.','pos-note'));
  $('posFields').append(node('h3','Товары из заказа'));
  if(!incoming&&!posted)$('posFields').append(node('p','CRM не передала точный состав. Выберите позиции и объёмы вручную по описанию: '+(o.detail||'нет описания'),'pos-note'));
  const box=node('div');$('posFields').append(box);
  const bottleBox=node('div');const availableBottles=node('div',null,'pos-bottles');
  function render(){
   box.replaceChildren();bottleBox.replaceChildren();
   for(const [sku,n] of selected){
    const p=lookup.get(sku),saved=manifest?.lines?.find(l=>l.sku===sku),bottle=sku.startsWith('bottle:'),un=p?.unit||saved?.unit||'pc';
    const row=node('div',null,'pos-row'),info=node('div',null,'pos-item');
    info.append(node('strong',p?.name||saved?.name||sku));
    if(posted||fixed&&!bottle){info.append(node('small',qty(n)+' '+unit(un)))}
    else{
     const input=node('input');input.type='number';input.inputMode='decimal';input.min=un==='ml'?'0.001':'1';input.step=un==='ml'?'0.001':'1';input.value=String(n);input.required=true;
     input.setAttribute('aria-label','Количество '+(p?.name||sku));input.oninput=()=>{const v=Number(input.value);selected.set(sku,input.value!==''&&Number.isFinite(v)&&v>0&&(un==='ml'||Number.isInteger(v))?v:0)};
     const remove=button('Удалить',()=>{selected.delete(sku);render()});info.append(input,remove)
    }
    if(!posted)info.append(node('small','На складе: '+qty(stockFor(sku)?.qty||0)+' '+unit(un)));
    row.append(info);(bottle?bottleBox:box).append(row);
   }
   if(!box.children.length)empty(box,'Товарные позиции не заполнены');
   if(!bottleBox.children.length)empty(bottleBox,'Флаконы не добавлены');
  }
  if(!fixed&&!posted){
   const search=field('Поиск товара','posCompositionSearch','search','');search.required=false;
   const choose=node('select');choose.setAttribute('aria-label','Товар из заказа');$('posFields').append(choose);
   const add=button('Добавить товар',()=>{const p=lookup.get(choose.value);if(!p)return;selected.set(p.sku,(selected.get(p.sku)||0)+(p.unit==='ml'?10:1));render()});$('posFields').append(add);
   function options(){const q=search.value.toLowerCase();choose.replaceChildren();for(const p of available.filter(p=>p.kind!=='bottle'&&perfumeSearch(p,q))){const opt=node('option',p.name+(p.brand?' · '+p.brand:''));opt.value=p.sku;choose.append(opt)}add.disabled=!choose.options.length}
   search.oninput=options;options();
  }
  $('posFields').append(node('h3','Флаконы'),bottleBox);
  if(!posted){for(const b of bottles)availableBottles.append(button('+ '+b.name.replace('Флакон ',''),()=>{selected.set(b.sku,(selected.get(b.sku)||0)+1);render()}));$('posFields').append(availableBottles,node('p','Флаконы не увеличивают сумму заказа. Добавьте фактически использованные.','pos-note'))}
  const pm=selectField('Способ оплаты *','posCheckPayment',[['','Выберите способ'],['cash','Наличные'],['sbp','СБП']]);pm.required=true;pm.value=entry?.payment||'';pm.disabled=!!entry?.shift_closed;
  const delivery=field('Доставка за наш счёт, ₽ *','posCheckDelivery','number',entry?.delivery_cost==null?'':String(entry.delivery_cost));delivery.min='0';
  if(!posted){const label=node('label');label.style.cssText='display:flex;align-items:center;gap:8px';const cb=node('input');cb.type='checkbox';cb.id='posCheckVerified';cb.required=true;cb.style.width='18px';label.append(cb,document.createTextNode('Состав и фактические флаконы проверены (включая отсутствие флаконов)'));$('posFields').append(label)}
  $('posFields').append(node('p','После статуса «Выполнен» выручка учитывается в операционном дне, склад списывается.','pos-note'));render();
 }
 async function retryOrderStock(o){
  if(busy||!confirm('Повторить списание по сохранённой комплектации?'))return;busy=true;draw();
  try{const r=await onlineStockRPC('post',{id:String(o.id)});if(!r?.posted)throw Error('Списание не подтверждено');status('Склад списан.')}
  catch(e){status(e.message,true)}
  finally{busy=false;draw();await refresh();await fetchOrders()}
 }
 function renderOrders(){
  if(!visible||tab!=='orders')return;
  const box=$('posOrders');if(!onlineOrders){empty(box,onlineStale?'Не удалось загрузить заказы. Повторите обновление.':'Загрузка заказов…');return}
  const entries=new Map((onlineReport?.entries||[]).map(o=>[String(o.id),o]));
  const filter=$('posOrderFilter').value,open=new Set([...box.querySelectorAll('details[open]')].map(e=>e.dataset.orderId));
  const rows=onlineOrders.filter(o=>filter==='all'||filter==='active'&&!['done','cancelled'].includes(o.state)||o.state===filter).sort((a,b)=>Number(b.at)-Number(a.at));
  box.replaceChildren();
  if(onlineStale)box.append(node('p','CRM временно недоступна. Последние полученные заказы.','pos-note'));
  for(const o of rows){const d=node('details'),key=String(o.id),entry=entries.get(key),manifest=onlineStock.get(key),summary=node('summary',(entry?.receipt_no||'Номер синхронизируется')+' · '+(opts.statuses[o.state]||o.state)+' · '+money(o.amount));d.dataset.orderId=key;d.open=open.has(key);d.append(summary,node('p',date(o.at)+(o.orderNo?' · Заказ CRM № '+o.orderNo:'')));
   const incoming=incomingOrderLines(o),lookup=new Map(catalog().map(p=>[p.sku,p]));
   d.append(node('h3','Состав чека'));
   if(manifest){for(const l of manifest.lines||[]){const row=node('div',null,'pos-cost');row.append(node('span',l.name),node('strong',qty(l.qty)+' '+unit(l.unit)));d.append(row)}}
   else if(incoming){for(const [sku,n] of incoming){const p=lookup.get(sku),row=node('div',null,'pos-cost');row.append(node('span',p.name),node('strong',qty(n)+' '+unit(p.unit)));d.append(row)}}
   else d.append(node('p',o.detail||'Состав не указан','pos-note'));
   const total=node('div',null,'pos-total');total.append(node('span','Сумма заказа'),node('strong',money(o.amount)));d.append(total);
   if(o.state==='done'){const label=entry?.state==='done'&&entry.day?(entry.day===onlineReport?.day?'Учтён в сегодняшнем операционном дне':'Учтён за '+String(entry.day).split('-').reverse().join('.')):'Дата завершения не подтверждена — не включён в дневную выручку';d.append(node('p',label,'pos-note'))}
   const payLabel=node('p','Оплата: '+(payments[entry?.payment]||'не выбрана'),'pos-note');
   const costLabel=node('p','Доставка за наш счёт: '+(entry?.delivery_cost==null?'не указана':money(entry.delivery_cost)),'pos-note');d.append(payLabel,costLabel);
   if(entry?.delivery_cost!=null)d.append(node('p','Сумма за вычетом доставки: '+money(Number(o.amount)-Number(entry.delivery_cost))+' (до учёта товара)','pos-note'));
   if(manifest?.posted_at){
    d.append(node('p',o.state==='done'?'Склад списан':'Склад ранее списан — требуется отдельная корректировка возврата','pos-note'));
    d.append(node('p','Известная себестоимость: '+money(manifest.known_cost)+(manifest.missing_cost?' · не рассчитано позиций: '+manifest.missing_cost:''),'pos-note'));
    if(!manifest.missing_cost&&entry?.delivery_cost!=null)d.append(node('p','Себестоимость с доставкой: '+money(Number(manifest.known_cost)+Number(entry.delivery_cost)),'pos-note'));
   }else d.append(node('p',manifest?.last_error?'Списание ожидает: '+manifest.last_error:manifest?'Комплектация подтверждена; склад ещё не списан':'Комплектация не подтверждена','pos-note'));

   const controls=node('div',null,'pos-cart-controls');
   const locked=onlineStale||busy||orderBusy||!entry||o.state==='cancelled';
   const edit=button(manifest?'Открыть чек':'Заполнить чек',()=>compositionDialog(o,manifest,entry));edit.disabled=locked;controls.append(edit);
   const statusSelect=node('select');statusSelect.setAttribute('aria-label','Статус '+(entry?.receipt_no||'заказа'));
   for(const [value,title] of Object.entries(opts.statuses)){const option=node('option',title);option.value=value;statusSelect.append(option)}
   statusSelect.value=o.state;statusSelect.disabled=locked||!!entry?.shift_closed||!!manifest?.posted_at;
   statusSelect.onchange=async()=>{
    const next=statusSelect.value;statusSelect.value=o.state;if(next===o.state)return;
    if(next==='done'&&(!manifest||!entry?.payment||entry?.delivery_cost==null)){status('Сначала заполните чек: флаконы, оплата и доставка.',true);compositionDialog(o,manifest,entry);return}
    if(!confirm('Перевести '+(entry?.receipt_no||'заказ')+' в статус «'+opts.statuses[next]+'»?'))return;
    busy=true;statusSelect.disabled=true;
    try{const r=await opts.changeOrderState(o,next,shop);if(r){onlineReport=r;renderOnline()}status('Статус заказа обновлён.')}
    catch(e){status(e.message,true)}
    finally{busy=false;ordersEpoch++;orderBusy=false;await refresh();await fetchOrders()}
   };
   const statusLabel=node('label','Статус заказа');statusLabel.append(statusSelect);d.append(statusLabel,controls);
   if(o.state==='done'&&manifest&&!manifest.posted_at){const b=button('Повторить списание',()=>retryOrderStock(o));b.disabled=locked;controls.append(b)}
   box.append(d);
  }
  if(!rows.length)box.append(node('p','Заказов с выбранным статусом нет.','pos-empty'));
 }
 function orderPaymentDialog(o,entry){
  dialog('Оплата заказа № '+(o.orderNo||String(o.id).slice(0,8)),async()=>{
   const p=$('posOrderPayment').value;if(!['cash','sbp'].includes(p))throw Error('Выберите способ оплаты');
   await onlineWrite(()=>opts.savePayment(o,p,shop));
  });if(!$('posDialog').open)return;
  const f=selectField('Способ оплаты','posOrderPayment',[['','Выберите способ'],['cash','Наличные'],['sbp','СБП']]);f.required=true;f.value=entry?.payment||'';
 }
 function orderDeliveryDialog(o,entry){
  dialog('Доставка заказа № '+(o.orderNo||String(o.id).slice(0,8)),async()=>{
   const raw=$('posDeliveryCost').value;if(raw==='')throw Error('Укажите стоимость доставки, либо 0');
   const n=Number(raw);if(!Number.isFinite(n)||n<0)throw Error('Некорректная стоимость');
   await onlineWrite(()=>opts.saveDelivery(o,n,shop));
  });if(!$('posDialog').open)return;
  field('Фактические расходы на доставку, ₽','posDeliveryCost','number',entry?.delivery_cost==null?'':String(entry.delivery_cost));
  $('posFields').append(node('p','Укажите 0, если доставка не потребовала расходов. Сумма входит в себестоимость заказа, не уменьшает выручку.','pos-note'));
 }
 function orderStateDialog(o,entry){
  dialog('Статус заказа № '+(o.orderNo||String(o.id).slice(0,8)),async()=>{
   const next=$('posOrderState').value;
   if(next==='done'&&o.state!=='done'&&!entry?.payment)throw Error('Сначала выберите способ оплаты');
   if(next==='done'&&o.state!=='done'&&entry?.delivery_cost==null)throw Error('Укажите стоимость доставки (0 ₽, если расходов нет)');
   if(next===o.state){$('posDialog').close();return}
   if(!confirm('Подтвердить изменение статуса заказа?'))return;
   await onlineWrite(()=>opts.changeOrderState(o,next,shop));
  });if(!$('posDialog').open)return;
  const f=selectField('Статус','posOrderState',Object.entries(opts.statuses));f.value=o.state;
 }
 async function onlineWrite(fn){
  if(busy)return;busy=true;$('posSubmit').disabled=true;draw();
  try{const r=await fn();if(r){onlineReport=r;renderOnline()}$('posDialog').close()}
  finally{busy=false;$('posSubmit').disabled=false;draw()}
  orderBusy=false;ordersEpoch++;await refresh();await fetchOrders();
 }
 async function fetchOrders(){
  if(!visible||orderBusy||busy||$('posDialog').open)return;
  const seq=++ordersEpoch,source=shop;orderBusy=true;$('posOrdersRefresh').disabled=true;
  try{
   const data=await opts.orders(source);
   if(seq!==ordersEpoch||source!==shop||!visible)return;
   if(!Array.isArray(data?.orders))throw Error('Нет данных CRM');
   onlineOrders=data.orders;
   if(!data.posOnlineReport||data.posOnlineSyncError)throw Error(data.posOnlineSyncError||'Дневной отчёт недоступен');
   const manifests=await onlineStockRPC('list',{},source);if(seq!==ordersEpoch||source!==shop||!visible)return;onlineStock=new Map((manifests||[]).map(x=>[String(x.id),x]));let report=data.posOnlineReport;const operatingDay=state?.shift?.operating_day;if(operatingDay&&report.day!==operatingDay){const a=await opts.db.rpc('perfume_pos_online_v1',{p_shop:source,p_action:'report',p_data:{day:operatingDay}});if(a.error)throw Error(a.error.message);report=a.data;}if(seq!==ordersEpoch||source!==shop||!visible)return;onlineReport=report;onlineStale=false;onlineLastSync=Date.now();
  }catch(e){if(seq===ordersEpoch&&visible){onlineStale=true;console.warn('POS online report',e.message)}}
  finally{if(seq===ordersEpoch){orderBusy=false;$('posOrdersRefresh').disabled=false;if(visible){renderOnline();renderOrders();loadWeeklyPayout()}}}
 }
 let assortData=null,assortSource=null,assortSeq=0;
 function classifyAssortment(rows,key){const ranked=rows.filter(x=>Number(x[key])>0).sort((a,b)=>Number(b[key])-Number(a[key])||a.name.localeCompare(b.name,'ru')),sum=ranked.reduce((n,x)=>n+Number(x[key]),0);let cumulative=0;const classes=new Map();for(const x of ranked){const share=Number(x[key])/sum*100;const group=cumulative<80?'A':cumulative<95?'B':'C';classes.set(x.sku,{group,share});cumulative+=share}return rows.map(x=>({...x,...(classes.get(x.sku)||{group:'—',share:0})}))}
 function assortmentRows(){if(!assortData||assortSource!==shop)return [];const data=new Map(assortData.items.map(x=>[x.sku,x])),list=new Map(catalog().filter(p=>p.unit==='ml'&&(p.active||data.has(p.sku))).map(p=>[p.sku,p]));for(const x of assortData.items)if(!list.has(x.sku))list.set(x.sku,{sku:x.sku,name:x.name,brand:''});return classifyAssortment([...list.values()].map(p=>{const x=data.get(p.sku)||{},stock=x.stock==null?null:Number(x.stock),cost=x.unit_cost==null?null:Number(x.unit_cost),observed=Number(x.observed_days||0),age=x.days_since_sale==null?null:Number(x.days_since_sale),avg=x.avg_stock==null?null:Number(x.avg_stock),rev=Number(x.retail_revenue||0),profit=Number(x.retail_profit||0),net=Number(x.net_out||0);return {...p,...x,stock,unit_cost:cost,ml:Number(x.ml||0),retail_revenue:rev,retail_profit:profit,observed_days:observed,avg_stock:avg,value:stock===0?0:stock==null||cost==null?null:stock*cost,turn:observed>=7&&avg>0?net/avg:null,cover:observed>=7&&net>0&&stock!=null?stock/(net/observed):null,margin:rev>0?profit/rev*100:null,idle:stock>0&&age>=30&&Number(x.stocked_days||0)>=30}}),$('posAssortMetric').value)}
 function renderAssortment(){const box=$('posAssortList'),summary=$('posAssortSummary');box.replaceChildren();summary.replaceChildren();if(!assortData||assortSource!==shop){empty(box,'Загрузка аналитики…');return}
 const rows=assortmentRows(),key=$('posAssortMetric').value,amount=rows.filter(x=>x.value!=null).reduce((s,x)=>s+x.value,0),idle=rows.filter(x=>x.idle),frozen=idle.reduce((s,x)=>s+(x.value||0),0),unknown=rows.filter(x=>x.stock>0&&x.value==null).length,unentered=rows.filter(x=>x.stock==null).length;
 const k=node('div',null,'pos-kpis');for(const [n,v] of [['Запасы по себестоимости',money(amount)],['Без продаж ≥30 дней',String(idle.length)],['Деньги в таких запасах',money(frozen)],['Без учёта остатка',String(unentered)]]){const a=node('div',n);a.append(node('strong',v));k.append(a)}summary.append(k);
 if(unknown)summary.append(node('p','Стоимость известна не полностью: '+unknown+' поз. с остатком без себестоимости.','pos-note'));if(Number(assortData.pending_online)>0)summary.append(node('p','Интернет-заказов без складского списания за период: '+assortData.pending_online+'. Объём и оборот могут быть занижены.','pos-note'));
 summary.append(node('p',assortData.from+' — '+assortData.to+' · завершённые дни. ABC учитывает только положительный вклад; возвраты учтены. A — до ~80%, B — следующие ~15%, C — остаток.','pos-note'));
 const abc=node('div');abc.style.cssText='display:flex;height:12px;border-radius:8px;overflow:hidden;background:#8882;margin:12px 0';const colors={A:'#477861',B:'#b89a58',C:'#a9a39a'};const legends=node('div');legends.style.cssText='display:flex;gap:12px;flex-wrap:wrap;margin-bottom:12px';for(const g of ['A','B','C']){const group=rows.filter(x=>x.group===g),share=group.reduce((s,x)=>s+x.share,0);const segment=node('div');segment.style.cssText='background:'+colors[g]+';width:'+share+'%';abc.append(segment);legends.append(node('small',g+' · '+group.length+' поз. · '+qty(share)+'%'))}summary.append(abc,legends);
 const q=$('posAssortQuery').value.toLocaleLowerCase('ru').trim(),filter=$('posAssortFilter').value;
 const sortKey=filter==='stock'?'value':filter==='turn'?'turn':filter==='margin'?'margin':filter==='idle'?'value':key;
 const filtered=rows.filter(p=>perfumeSearch(p,q)&&(!['A','B','C','idle'].includes(filter)||filter==='idle'&&p.idle||p.group===filter)).sort((a,b)=>(b[sortKey]??-Infinity)-(a[sortKey]??-Infinity)||a.name.localeCompare(b.name,'ru'));
 for(const p of filtered){const card=node('div',null,'pos-card');card.style.cssText='margin:10px 0';const head=node('div',null,'pos-head'),name=node('strong',p.name),group=node('strong',p.group==='—'?'Нет вклада':p.group+' · '+qty(p.share)+'%');group.style.color=colors[p.group]||'var(--muted)';head.append(name,group);card.append(head);if(p.idle)card.append(node('p','Без продаж от 30 дней · проверьте спрос','pos-note'));
 const grid=node('div',null,'pos-kpis');for(const [n,v] of [['Продано, нетто',qty(p.ml)+' мл'],['Остаток',p.stock==null?'—':qty(p.stock)+' мл'],['Запасы',p.value==null?'—':money(p.value)],['Маржа розницы',p.margin==null?'—':qty(p.margin)+'%']]){const a=node('div',n);a.append(node('strong',v));grid.append(a)}card.append(grid);
 const detail=node('details');detail.append(node('summary','Оборачиваемость и прибыль'));for(const [n,v] of [['Выручка розницы',money(p.retail_revenue)],['Валовая прибыль розницы',money(p.retail_profit)],['Средний остаток на конец дня',p.avg_stock==null?'—':qty(p.avg_stock)+' мл'],['Оборотов за '+p.observed_days+' дн.',p.turn==null?'—':qty(p.turn)],['Прогноз запаса',p.cover==null?'—':qty(p.cover)+' дн.'],['Последняя продажа / списание заказа',p.last_sale||'Не зарегистрирована'],['Дней наблюдения',String(p.observed_days)]]){const row=node('div',null,'pos-cost');row.append(node('small',n),node('strong',v));detail.append(row)}card.append(detail);box.append(card)}if(!box.children.length)empty(box,'Нет подходящих ароматов');
 }
 async function loadAssortment(){if(!visible||!ready||tab!=='assortment')return;const token=++assortSeq,source=shop,days=Number($('posAssortDays').value);$('posAssortRefresh').disabled=true;try{const r=await opts.db.rpc('perfume_pos_assortment_v1',{p_shop:source,p_days:days});if(token!==assortSeq||source!==shop||!visible)return;if(r.error)throw Error(r.error.message);if(!Array.isArray(r.data?.items))throw Error('Некорректный отчёт');assortData=r.data;assortSource=source;renderAssortment()}catch(e){if(token===assortSeq){assortData=null;assortSource=null;$('posAssortSummary').replaceChildren();empty($('posAssortList'),'Аналитика недоступна: '+e.message)}}finally{if(token===assortSeq)$('posAssortRefresh').disabled=false}}
 let journalSeq=0,journalRows=[],journalSource=null,journalMore=false,journalFingerprint='',journalLoading=false;
 const journalNames={sale:'Продажа',refund:'Возврат',cash_in:'Внесение наличных',cash_out:'Изъятие наличных',expense:'Расход',shift_open:'Открытие смены',shift_close:'Закрытие смены',receipt:'Приход товара',count:'Корректировка остатка',writeoff:'Списание',transfer_in:'Перемещение · приход',transfer_out:'Перемещение · расход',online_sale:'Списание интернет-заказа',inventory:'Инвентаризация',order_stock:'Подтверждение комплектации',order_change:'Изменение интернет-заказа',reorder_change:'Настройка запасов'};
 const journalLabels={payment:'Оплата',cost:'Себестоимость',at_cost:'По себестоимости',restored_cost:'Восстановленная себестоимость',withdrawal_category:'Категория изъятия',already_accounted:'Уже учтён в расходах',opening_cash:'Размен',expected_cash:'Ожидалось',closing_cash:'Фактически',difference:'Расхождение',delta:'Изменение остатка',before_qty:'До',after_qty:'После',unit_cost:'Себестоимость единицы',count:'Пересчитано',changed:'Расхождений',shortage:'Недостача',surplus:'Излишки',missing_cost:'Без себестоимости',posted_at:'Склад списан',state:'Статус',delivery_cost:'Доставка',amount:'Сумма заказа',order_no:'Номер заказа',min_qty:'Минимум',target_qty:'Целевой запас'};
 const journalValues={new:'Новый',confirmed:'Подтверждён',assembling:'Собирается',ready:'Готов',sent:'Отправлен',done:'Выполнен',cancelled:'Отменён',cash:'Наличные',sbp:'СБП',card:'Карта',store:'Магазин',collection:'Инкассация',purchase:'Закупка',other:'Прочее',rent:'Аренда',salary:'Зарплата',marketing:'Маркетинг',delivery:'Доставка'};
 function journalValue(key,v,d={}){if(v==null)return '—';if(typeof v==='boolean')return v?'Да':'Нет';if(['cost','restored_cost','opening_cash','expected_cash','closing_cash','difference','unit_cost','shortage','surplus','delivery_cost','amount'].includes(key))return money(v);if(['delta','before_qty','after_qty'].includes(key))return qty(v)+' '+unit(d.unit);if(['min_qty','target_qty','count','changed','missing_cost'].includes(key))return qty(v);if(key==='posted_at')return date(v);return journalValues[v]||String(v)}
 function journalDates(){if(!$('posJournalTo').value){const to=moscowDay();$('posJournalTo').value=to;$('posJournalFrom').value=new Date(Date.parse(to)-6*86400000).toISOString().slice(0,10)}$('posJournalTo').max=moscowDay();$('posJournalFrom').max=moscowDay()}
 function renderJournal(){const box=$('posJournalList');box.replaceChildren();if(journalSource!==shop){empty(box,'Выберите период и загрузите журнал.');$('posJournalMore').hidden=true;return}
 let lastDay='';for(const e of journalRows){const day=new Date(e.at).toLocaleDateString('ru-RU',{timeZone:'Europe/Moscow'});if(day!==lastDay){const h=node('h3',day);h.style.margin='18px 0 8px';box.append(h);lastDay=day}
 const card=node('div',null,'pos-card');card.style.cssText='margin:8px 0;padding:12px';const head=node('div',null,'pos-head'),name=node('strong',journalNames[e.kind]||e.kind),at=node('small',new Date(e.at).toLocaleTimeString('ru-RU',{timeZone:'Europe/Moscow',hour:'2-digit',minute:'2-digit'}));head.append(name,at);card.append(head);
 const subject=node('div',null,'pos-cost');subject.append(node('span',journalValues[e.subject]||e.subject));if(e.amount!=null)subject.append(node('strong',(Number(e.amount)>0?'+':'')+money(e.amount)));card.append(subject,node('small',e.actor?'Администратор':'Исполнитель не зафиксирован'));if(e.reason)card.append(node('p',e.reason,'pos-note'));
 const d=e.detail||{},detail=node('details');detail.append(node('summary','Подробности'));let fields=0;
 const add=(label,value)=>{const line=node('div',null,'pos-cost');line.style.cssText='padding:5px 0;align-items:flex-start';line.append(node('small',label),node('strong',value));detail.append(line);fields++};
 if(d.after){for(const [key,val] of Object.entries(d.after)){const old=d.before?.[key];if(!d.before||old!==val)add(journalLabels[key]||key,(d.before?journalValue(key,old)+' → ':'')+journalValue(key,val))}}
 else for(const [key,label] of Object.entries(journalLabels)){if(Object.prototype.hasOwnProperty.call(d,key))add(label,journalValue(key,d[key],d))}
 for(const l of d.lines||[]){if(e.kind==='inventory')add(l.name,qty(l.expected)+' → '+qty(l.actual)+' '+unit(l.unit));else add(l.name,qty(l.qty)+' '+unit(l.unit)+(l.total==null?'':' · '+money(l.total)))}
 if(fields)card.append(detail);box.append(card)}if(!journalRows.length)empty(box,'За выбранный период операций нет.');
 $('posJournalMore').hidden=!journalMore;$('posJournalMore').disabled=journalLoading;$('posJournalStatus').textContent='Показано '+journalRows.length+' операций. Продажа и её складские движения — отдельные связанные записи, не суммируйте их как выручку.';
 }
 async function loadJournal(append=false){if(!visible||!ready||tab!=='journal')return;const source=shop,from=$('posJournalFrom').value,to=$('posJournalTo').value,category=$('posJournalCategory').value,query=$('posJournalQuery').value.trim(),fingerprint=JSON.stringify([source,from,to,category,query]);if(!from||!to||from>to||to>moscowDay()||(Date.parse(to)-Date.parse(from))/86400000>365){$('posJournalStatus').textContent='Выберите корректный период до 366 дней.';return}if(append&&(journalLoading||fingerprint!==journalFingerprint||!journalMore))return;
 const seq=++journalSeq,last=append?journalRows[journalRows.length-1]:null;if(!append){journalRows=[];journalSource=null;journalMore=false;journalFingerprint=fingerprint;empty($('posJournalList'),'Загрузка журнала…');$('posJournalMore').hidden=true}
 journalLoading=true;$('posJournalRun').disabled=true;$('posJournalMore').disabled=true;
 try{const r=await opts.db.rpc('perfume_pos_journal_v1',{p_shop:source,p_from:from,p_to:to,p_category:category,p_query:query,p_before_at:last?.at||null,p_before_id:last?.eid||null});if(seq!==journalSeq||source!==shop||!visible)return;if(r.error)throw Error(r.error.message);if(!Array.isArray(r.data?.items))throw Error('Некорректный ответ');journalRows=append?[...journalRows,...r.data.items]:r.data.items;journalSource=source;journalMore=!!r.data.has_more;renderJournal()}catch(e){if(seq===journalSeq){$('posJournalStatus').textContent='Журнал недоступен: '+e.message;if(!append)empty($('posJournalList'),'Не удалось загрузить журнал.')}}finally{if(seq===journalSeq){journalLoading=false;$('posJournalRun').disabled=false;$('posJournalMore').disabled=false}}
 }
 function syncWorkspace(){
  root.dataset.posWorkspace=workspace;root.dataset.posActiveTab=tab;
  $('posWorkspaceHeading').textContent={cashier:'Кассир',warehouse:'Склад',finance:'Финансы'}[workspace];
  for(const b of root.querySelectorAll('[data-pos-tab]'))b.hidden=!workspaceTabs[workspace].includes(b.dataset.posTab);
  for(const group of root.querySelectorAll('.pos-nav-group'))group.hidden=![...group.querySelectorAll('[data-pos-tab]')].some(b=>!b.hidden);
 }
 function setWorkspace(next,initial){if(busy||$('posDialog').open||!workspaceTabs[next])return false;workspace=next;const wanted=initial&&workspaceTabs[next].includes(initial)?initial:next==='cashier'&&shop==='minina'?'orders':workspaceTabs[next][0];setTab(wanted);return true;}
 function setTab(t){if(busy||$('posDialog').open||!workspaceTabs[workspace].includes(t))return;tab=t;syncWorkspace();$('posMainCash').hidden=t!=='cash';drawWeeklyBuyNotice();drawWeeklyPayout();if(t==='payouts')loadWeeklyPayout();$('posDailyContext').hidden=!['sale','cash','shifts'].includes(t);for(const b of root.querySelectorAll('[data-pos-tab]'))b.setAttribute('aria-pressed',String(b.dataset.posTab===t));for(const p of root.querySelectorAll('[data-pos-pane]'))p.hidden=p.dataset.posPane!==t;if(t==='stock'){renderStock();loadPurchases()}if(t==='purchases'){renderPurchases();loadPurchases()}if(t==='weeklybuy'){renderWeeklyBuy();loadPurchases()}if(t==='assortment'){renderAssortment();loadAssortment()}if(t==='history'||t==='movements')renderHistory();if(t==='journal'){journalDates();loadJournal()}if(t==='shifts'){renderShifts();if(!$('posEditDay').value)$('posEditDay').value=state?.shift?.operating_day||moscowDay();loadDayEditor()}if(t==='finance'){reportDates();renderFinance();periodReport()}if(t==='orders'){renderOrders();fetchOrders()}}
 function field(label,id,type,initial='',step){const l=node('label',label),f=node('input');f.id=id;f.type=type;f.value=initial;f.required=true;if(type==='number'){f.min='0';f.step=step||'0.01';f.inputMode='decimal'}l.append(f);$('posFields').append(l);return f}
 function selectField(label,id,values){const l=node('label',label),f=node('select');f.id=id;for(const [v,t] of values){const o=node('option',t);o.value=v;f.append(o)}l.append(f);$('posFields').append(l);return f}
 function dialog(title,fn){if(!ready||busy||pending.has(shop))return;$('posDialogTitle').textContent=title;$('posFields').replaceChildren();formStatus('');dialogAction=fn;$('posDialog').showModal()}
 async function write(action,payload){const source=shop;busy=true;draw();$('posSubmit').disabled=true;try{const result=await rpc(action,payload,source);if(!result||typeof result!=='object')throw Error('Ответ операции не подтверждён');return result}finally{busy=false;$('posSubmit').disabled=false;draw()}}

 let dayEditSeq=0;
 async function dayRPC(action,data,source=shop){const r=await opts.db.rpc('perfume_pos_day_v1',{p_shop:source,p_action:action,p_data:data});if(r.error)throw Error(r.error.message);return r.data}
 function resetDayEditor(){dayEditSeq++;$('posLoadDay').disabled=false;$('posEditDay').value='';$('posEditDay').max=moscowDay();empty($('posDayRecords'),'Выберите операционный день.')}
 async function loadDayEditor(){const day=$('posEditDay').value,source=shop,seq=++dayEditSeq,box=$('posDayRecords');$('posEditDay').max=moscowDay();if(!day||day>moscowDay()){empty(box,'Выберите прошедший или сегодняшний день.');return}if(!ready){empty(box,'Дождитесь подключения кассы.');return}empty(box,'Загружаем операции…');$('posLoadDay').disabled=true;try{const data=await dayRPC('list',{day},source);if(seq!==dayEditSeq||shop!==source)return;renderDayEditor(data,source)}catch(e){if(seq===dayEditSeq)empty(box,'Не удалось загрузить день: '+e.message)}finally{if(seq===dayEditSeq)$('posLoadDay').disabled=false}}
 function renderDayEditor(data,source){const box=$('posDayRecords'),day=data.day;box.replaceChildren();let count=0;const section=(label,rows,kind,describe)=>{if(!rows?.length)return;box.append(node('h3',label));for(const row of rows){count++;const card=node('div',null,'pos-row'),info=node('div',null,'pos-item'),v=describe(row);info.append(node('strong',v[0]),node('small',v[1]||''));card.append(info);if(kind&&!(kind==='sale'&&row.refunded)){const b=button('Изменить',()=>{if(shop===source&&$('posEditDay').value===day)editDayRow(kind,row,day,source)});card.append(b)}box.append(card)}};
 section('Смены',data.shifts,'shift',r=>[r.closed_at?'Закрытая смена':'Открытая смена','Начало '+money(r.opening_cash)+(r.closed_at?' · факт '+money(r.closing_cash):'')]);
 section('Чеки',data.sales,'sale',r=>[(r.receipt_no||'Чек')+' · '+money(r.total),paymentName(r.payment)+(r.refunded?' · возврат':'')+' · '+(r.lines||[]).map(l=>l.name+' '+qty(l.qty)+' '+unit(l.unit)).join(', ')]);
 section('Наличные',data.cash,'cash',r=>[(Number(r.delta)>0?'Внесение +':'Изъятие −')+money(Math.abs(Number(r.delta))),r.reason+(r.withdrawal_category?' · '+categoryName(r.withdrawal_category):'')]);
 section('Расходы',data.expenses,'expense',r=>[money(r.amount)+' · '+categoryName(r.category),paymentName(r.payment)+' · '+r.reason]);
 section('Возвраты',data.refunds,null,r=>[money(r.amount),r.reason]);section('Интернет-заказы',data.online,null,r=>[(r.receipt_no||'Заказ')+' · '+money(r.amount),paymentName(r.payment||'Не указано')]);if(!count)empty(box,'За выбранную дату операций нет.');
 if(data.corrections?.length){const history=node('details');history.append(node('summary','История исправлений · '+data.corrections.length));for(const r of data.corrections){const row=node('div',null,'pos-row');row.append(node('span',({edit_sale:'Чек',edit_cash:'Движение наличных',edit_expense:'Расход',edit_shift:'Смена'})[r.kind]||r.kind),node('small',date(r.created_at)+' · '+r.reason));history.append(row)}box.append(history)}}
 function editDayRow(kind,row,day,source){if(!ready||busy||shop!==source)return;let request=null;const title={sale:'Исправить чек',cash:'Исправить движение наличных',expense:'Исправить расход',shift:'Исправить остатки смены'}[kind];
 dialog(title,async()=>{const correction_reason=$('posCorrectionReason').value.trim();if(!correction_reason)throw Error('Укажите причину исправления');const payload={day,id:row.id,version:row.version,correction_reason};
 if(kind==='sale'){payload.payment=$('posEditPayment').value;payload.prices=row.lines.map((l,i)=>({sku:l.sku,price:Number($('posEditPrice'+i).value)}));if(row.lines.some((l,i)=>$('posEditPrice'+i).value===''))throw Error('Укажите цены');}
 if(kind==='cash'||kind==='expense'){const raw=$('posEditAmount').value;if(raw==='')throw Error('Укажите сумму');payload.amount=Number(raw);payload.reason=$('posEditReason').value.trim();payload.category=$('posEditCategory')?.value||null;if(kind==='expense')payload.payment=$('posEditPayment').value;if(kind==='cash')payload.already_accounted=payload.category==='store'&&!!$('posEditAccounted')?.checked;}
 if(kind==='shift'){if($('posEditOpening').value===''||(row.closed_at&&$('posEditClosing').value===''))throw Error('Укажите остаток');payload.opening_cash=Number($('posEditOpening').value);payload.closing_cash=row.closed_at?Number($('posEditClosing').value):null;}
 if(shop!==source)throw Error('Магазин изменился');const fingerprint=JSON.stringify(payload);if(request?.fingerprint!==fingerprint)request={fingerprint,id:crypto.randomUUID()};payload.request_id=request.id;
 busy=true;draw();$('posSubmit').disabled=true;try{const result=await dayRPC('edit_'+kind,payload,source);if(!result?.saved)throw Error('Исправление не подтверждено');$('posDialog').close()}finally{busy=false;$('posSubmit').disabled=false;draw()}await refresh();await loadDayEditor();status('Исправление сохранено. История изменений доступна в операционном дне.');
 });if(!$('posDialog').open)return;$('posFields').append(node('p',names[source]+' · '+day.split('-').reverse().join('.'),'pos-note'));
 if(kind==='sale'){const p=selectField('Способ оплаты','posEditPayment',[['cash','Наличные'],['sbp','СБП']]);p.value=row.payment;row.lines.forEach((l,i)=>{const f=field(l.name+' · '+qty(l.qty)+' '+unit(l.unit)+' · цена за единицу','posEditPrice'+i,'number',String(l.unit_price),row.at_cost?'any':'0.01');f.disabled=!!row.at_cost||String(l.sku).startsWith('bottle:')});$('posFields').append(node('p','Меняются цены и оплата. Состав и объём чека сохраняются; для изменения состава используйте возврат и новый чек.','pos-note'))}
 if(kind==='cash'||kind==='expense'){field('Сумма, ₽','posEditAmount','number',String(kind==='cash'?Math.abs(Number(row.delta)):row.amount));field('Комментарий к операции','posEditReason','text',row.reason||'').maxLength=220;if(kind==='expense'){const p=selectField('Способ оплаты','posEditPayment',[['sbp','СБП'],['bank','Банковский перевод']]);p.value=row.payment;const cat=selectField('Категория','posEditCategory',Object.entries(expenseNames));cat.value=row.category}else if(Number(row.delta)<0){const cat=selectField('Категория','posEditCategory',Object.entries(withdrawalNames));cat.value=row.withdrawal_category;const l=node('label','Расход уже учтён в заказе'),check=node('input');check.type='checkbox';check.id='posEditAccounted';check.checked=!!row.already_accounted;check.style.width='20px';l.append(check);$('posFields').append(l);const sync=()=>{check.disabled=cat.value!=='store';if(check.disabled)check.checked=false};cat.onchange=sync;sync()}}
 if(kind==='shift'){field('Наличные на начало, ₽','posEditOpening','number',String(row.opening_cash));if(row.closed_at)field('Фактические наличные при закрытии, ₽','posEditClosing','number',String(row.closing_cash))}
 field('Причина исправления *','posCorrectionReason','text','').maxLength=220;
 }

 function readShiftCash(raw){const value=Number(raw);if(String(raw).trim()===''||!Number.isFinite(value)||value<0)throw Error('Укажите фактический остаток наличных (0 или больше).');return value}
 function shiftDialog(){const sh=state?.shift;if(sh){if(draft().size){status('Завершите или очистите черновик перед закрытием смены.',true);return}dialog('Закрыть смену',async()=>{const cash=readShiftCash($('posShiftCash').value);if(!confirm('Закрыть смену с фактическим остатком '+money(cash)+'?'))return;const r=await write('close',{shift_id:sh.id,cash});$('posDialog').close();await refresh();status('Смена закрыта. Расхождение наличных: '+money(r.difference));});$('posFields').append(node('p','Ожидается в кассе: '+money(state.cash_account?.expected??(Number(sh.opening_cash)+Number(state.summary.cash)+Number(state.online_shift?.cash||0)))));field('Фактические наличные, ₽','posShiftCash','number','')}else{dialog('Открыть операционный день',async()=>{const day=$('posShiftDay').value,raw=$('posShiftCash').value;if(!day||day>moscowDay()||raw==='')throw Error('Укажите дату и фактический остаток');await write('open',{day,cash:readShiftCash(raw)});$('posDialog').close();await refresh()});const dateInput=field('Операционный день (МСК)','posShiftDay','date',moscowDay());dateInput.max=moscowDay();dateInput.min='2000-01-01';const cashInput=field('Наличные на начало дня, ₽','posShiftCash','number',String(state?.main_cash?.cash??0));dateInput.onchange=()=>{cashInput.value=dateInput.value===moscowDay()?String(state?.main_cash?.cash??0):''};$('posFields').append(node('p','Можно открыть прошедший день. Чеки, внесения, изъятия и расходы попадут в выбранную дату.','pos-note'))}}


 function cashDialog(action){
  const sh=state?.shift,ca=state?.cash_account,isOut=action==='cash_out';let request=null;
  if(!sh||!ca)return;
  dialog(isOut?'Изъятие наличных':'Внесение наличных',async()=>{
   const raw=$('posCashAmount').value,amount=Number(raw),reason=$('posCashReason').value.trim(),category=isOut?$('posCashCategory').value:null;
   if(raw===''||!Number.isFinite(amount)||amount<=0)throw Error('Укажите сумму');
   if(isOut&&!Object.prototype.hasOwnProperty.call(withdrawalNames,category))throw Error('Выберите категорию изъятия');
   if(!reason)throw Error('Заполните обязательный комментарий');
   if(isOut&&amount>Number(ca.expected))throw Error('Недостаточно наличных');
   const payload={shift_id:sh.id,amount,reason,...(isOut?{category,already_accounted:category==='store'&&$('posCashAccounted').checked}:{})},fingerprint=JSON.stringify(payload);
   if(request?.fingerprint!==fingerprint)request={fingerprint,id:crypto.randomUUID()};
   payload.request_id=request.id;
   const r=await write(action,payload);if(!r.saved)throw Error('Операция не подтверждена');
   $('posDialog').close();await refresh();if(tab==='finance')await periodReport();status('Движение наличных сохранено.');
  });if(!$('posDialog').open)return;
  $('posFields').append(node('p','Ожидаемый остаток: '+money(ca.expected),'pos-note'));
  const amount=field('Сумма, ₽ *','posCashAmount','number','','0.01');amount.min='0.01';if(isOut)amount.max=String(ca.expected);
  if(isOut){
   const category=selectField('Категория изъятия *','posCashCategory',[['','Выберите категорию'],...Object.entries(withdrawalNames)]);category.required=true;category.value='';
   const note=node('p','', 'pos-note');
   const label=node('label');label.style.cssText='display:flex;align-items:center;gap:8px';label.hidden=true;
   const cb=node('input');cb.type='checkbox';cb.id='posCashAccounted';cb.style.width='18px';label.append(cb,document.createTextNode('Доставка уже учтена в интернет-заказе'));
   $('posFields').append(label,note);
   category.onchange=()=>{cb.checked=false;label.hidden=category.value!=='store';note.textContent=category.value==='collection'?'Инкассация уменьшает наличные, но не прибыль.':category.value==='purchase'?'Закупка уменьшает наличные. Себестоимость учитывается отдельно через склад.':''};
  }
  const reason=field(isOut?'Комментарий — за что заплатили *':'Комментарий *','posCashReason','text','');reason.maxLength=220;reason.placeholder=isOut?'Например: аренда за декабрь':'Источник внесения';
 }
 async function inventoryRPC(action,data={},source=shop){const r=await opts.db.rpc('perfume_pos_inventory_v1',{p_shop:source,p_action:action,p_data:data});if(r.error)throw Error(r.error.message);return r.data}
 function inventoryDialog(){
  if(!ready||busy)return;const source=shop, rows=items().filter(p=>p.active||p.kind==='bottle'||stockFor(p.sku)).map(p=>{const s=stockFor(p.sku);return {...p,expected:Number(s?.qty||0),stamp:s?.updated_at||null,cost:p.unit==='ml'?(s?.effective_unit_cost??state.recipes?.find(r=>r.sku===p.sku)?.cost_per_ml??null):(s?.effective_unit_cost??null),actual:''}}).sort((a,b)=>a.name.localeCompare(b.name,'ru'));
  let request=null;const valid=p=>p.actual!==''&&Number.isFinite(Number(p.actual))&&Number(p.actual)>=0&&Number(p.actual)<=1000000&&Math.abs(Number(p.actual)*1000-Math.round(Number(p.actual)*1000))<.00001&&(p.unit!=='pc'||Number.isInteger(Number(p.actual)));
  dialog('Инвентаризация · '+names[source],async()=>{
   if(source!==shop)throw Error('Магазин изменился. Начните сверку заново.');
   const filled=rows.filter(p=>p.actual!==''),reason=$('posInvReason').value.trim();
   if(!filled.length||filled.some(p=>!valid(p)))throw Error('Заполните корректные фактические остатки.');
   if(!reason)throw Error('Укажите комментарий.');
   if(filled.some(p=>p.unit==='pc'&&p.expected===0&&Number(p.actual)>0))throw Error('Для новых флаконов и упаковки сначала оформите приход с закупочной стоимостью.');
   const payload={reason,lines:filled.map(p=>({sku:p.sku,expected_qty:p.expected,expected_updated_at:p.stamp,actual_qty:Number(p.actual)}))},fingerprint=JSON.stringify(payload);
   if(request?.fingerprint!==fingerprint){if(!confirm('Провести сверку '+filled.length+' позиций магазина '+names[source]+'? Остатки изменятся только по заполненным строкам.'))return;request={fingerprint,id:crypto.randomUUID()}}
   busy=true;draw();$('posSubmit').disabled=true;
   try{const r=await inventoryRPC('commit',{...payload,request_id:request.id},source);if(!r?.saved)throw Error('Сверка не подтверждена');$('posDialog').close();status('Инвентаризация сохранена: '+r.count+' позиций, расхождений '+r.changed+'. Недостача '+money(r.shortage)+', излишки '+money(r.surplus)+(r.missing_cost?' · без себестоимости: '+r.missing_cost:''));}
   finally{busy=false;$('posSubmit').disabled=false;draw()}
   await refresh();
  });if(!$('posDialog').open)return;
  $('posFields').append(node('p','Заполняйте только пересчитанные позиции. Пустые строки не изменятся. 0 — подтверждённое отсутствие. Сверка проводится целиком или не проводится вовсе.','pos-note'));
  const search=field('Поиск товара','posInvQuery','search','');search.required=false;
  const filter=selectField('Показать','posInvFilter',[['all','Все'],['ml','Ароматы'],['pc','Флаконы и упаковка'],['filled','Пересчитанные'],['diff','Расхождения']]);filter.required=false;
  const summary=node('div',null,'pos-note'),list=node('div');$('posFields').append(summary,list);
  const reason=field('Комментарий к сверке','posInvReason','text','Плановая инвентаризация');reason.maxLength=180;
  function totals(){const filled=rows.filter(valid),diff=filled.filter(p=>Number(p.actual)!==p.expected);let loss=0,gain=0,unknown=0;for(const p of diff){const d=Number(p.actual)-p.expected;if(p.cost==null)unknown++;else if(d<0)loss+=Math.round(-d*Number(p.cost)*100)/100;else gain+=Math.round(d*Number(p.cost)*100)/100}summary.textContent='Пересчитано '+filled.length+' из '+rows.length+' · расхождений '+diff.length+' · недостача '+money(loss)+' · излишки '+money(gain)+(unknown?' · без себестоимости: '+unknown:'');}
  function render(){list.replaceChildren();const q=search.value.toLocaleLowerCase('ru').trim(),f=filter.value;for(const p of rows.filter(p=>perfumeSearch(p,q)&&(f==='all'||f===p.unit||f==='filled'&&p.actual!==''||f==='diff'&&valid(p)&&Number(p.actual)!==p.expected))){const row=node('div',null,'pos-row'),info=node('div',null,'pos-item');info.append(node('strong',p.name),node('small','Учёт: '+qty(p.expected)+' '+unit(p.unit)+(p.stamp?'':' · остаток не задан')));const delta=node('small');const input=node('input');input.type='number';input.inputMode=p.unit==='pc'?'numeric':'decimal';input.min='0';input.max='1000000';input.step=p.unit==='pc'?'1':'0.001';input.placeholder='Факт';input.value=p.actual;input.style.cssText='width:92px;flex-shrink:0;font-size:16px';input.setAttribute('aria-label','Фактический остаток '+p.name);
   const detail=()=>{if(p.actual===''){delta.textContent='Не пересчитано';return}if(!valid(p)){delta.textContent='Проверьте количество';return}const d=Number(p.actual)-p.expected;delta.textContent=d===0?'Совпадает':(d<0?'Недостача ':'Излишек +')+qty(d)+' '+unit(p.unit)+(p.cost==null?' · стоимость неизвестна':' · '+money(Math.abs(d)*Number(p.cost)));if(p.unit==='pc'&&p.expected===0&&Number(p.actual)>0)delta.textContent='Сначала оформите приход с закупочной стоимостью';};input.oninput=()=>{p.actual=input.value;detail();totals()};detail();info.append(delta);row.append(info,input);list.append(row)}if(!list.children.length)empty(list,'Нет подходящих позиций');totals()}
  search.oninput=render;filter.onchange=render;render();
 }
 async function inventoryHistory(){
  if(!ready||busy)return;const source=shop;dialog('История сверок · '+names[source],async()=>{$('posDialog').close()});if(!$('posDialog').open)return;
  const target=node('div');$('posFields').append(target);empty(target,'Загрузка…');
  try{const data=await inventoryRPC('history',{},source);if(source!==shop||!target.isConnected)return;target.replaceChildren();if(!Array.isArray(data)||!data.length){empty(target,'Сверок пока нет.');return}for(const r of data){const box=node('details');box.style.cssText='padding:10px 0;border-bottom:1px solid #8885';const heading=node('summary',date(r.created_at)+' · '+r.count+' поз. · расхождений '+r.changed);box.append(heading,node('p',r.reason+' · Недостача '+money(r.shortage)+' · Излишки '+money(r.surplus)+(r.missing_cost?' · без себестоимости '+r.missing_cost:''),'pos-note'));for(const l of r.lines||[])box.append(node('p',l.name+': '+qty(l.expected)+' → '+qty(l.actual)+' '+unit(l.unit)+(l.value==null?' · стоимость неизвестна':' · '+money(l.value)),'pos-note'));target.append(box)}}catch(e){empty(target,'Не удалось загрузить: '+e.message)}
 }
 const stockWriteoffReasons=['Заправка пробника','Недостача','Кража','Недостача инвентаризации','Прочее'];
 function stockMovementReason(mode,category,comment){const text=String(comment??'').trim();if(mode!=='writeoff'){if(!text||[...text].length>220)throw Error('Укажите причину / документ (до 220 символов)');return text}if(!stockWriteoffReasons.includes(category))throw Error('Выберите причину списания');const reason=category+(text?' · '+text:'');if([...reason].length>220)throw Error('Слишком длинный комментарий');return reason}
 function stockDialog(sku){
  let stockRequest=null,requestSource=shop;
  dialog('Складская операция',async()=>{
   if(shop!==requestSource)throw Error('Магазин изменился. Откройте операцию заново.');
   const p=items().find(p=>p.sku===$('posStockSku').value),mode=$('posStockMode').value,raw=$('posQty').value,n=Number(raw);
   const reason=stockMovementReason(mode,$('posWriteoffReason').value,$('posReason').value);
   if(!p||!reason||raw===''||!Number.isFinite(n)||n<0||mode!=='count'&&n<=0||p.unit==='pc'&&!Number.isInteger(n))throw Error('Проверьте количество и причину');
   const expected=Number(stockFor(p.sku)?.qty||0),advanced=mode==='writeoff'||mode==='transfer';
   if(advanced&&n>expected)throw Error('Недостаточно товара для операции');
   const purchase=$('posPurchase').value;
   if(p.unit==='pc'&&mode==='receipt'&&(purchase===''||!Number.isFinite(Number(purchase))||Number(purchase)<0))throw Error('Укажите закупочную стоимость партии');
   const payload={sku:p.sku,qty:n,reason,expected_qty:expected,total_cost:p.unit==='pc'&&mode==='receipt'?Number(purchase):0};
   const fingerprint=JSON.stringify([mode,payload]);
   if(stockRequest?.fingerprint!==fingerprint)stockRequest={fingerprint,id:crypto.randomUUID()};
   payload.request_id=stockRequest.id;
   if(advanced){
    busy=true;draw();$('posSubmit').disabled=true;
    try{const r=await opts.db.rpc('perfume_pos_stock_v1',{p_shop:requestSource,p_action:mode,p_data:payload});if(r.error)throw Error(r.error.message);if(!r.data?.saved)throw Error('Операция не подтверждена')}
    finally{busy=false;$('posSubmit').disabled=false;draw()}
   }else await write(mode,payload);
   stockRequest=null;$('posDialog').close();await refresh();status('Складская операция сохранена.');
  });
  if(!$('posDialog').open)return;
  const options=items().filter(p=>p.active||p.kind==='bottle'||stockFor(p.sku)).sort((a,b)=>a.name.localeCompare(b.name,'ru'));
  const select=selectField('Товар','posStockSku',options.map(p=>[p.sku,p.name]));if(sku)select.value=sku;
  const target=shop==='gagarin'?'Минина':'Гагарин';
  const mode=selectField('Операция','posStockMode',[['receipt','Приход'],['count','Инвентаризация'],['writeoff','Списание'],['transfer','Перемещение → '+target]]);
  const n=field('Количество','posQty','number','','0.001'),c=field('Закупочная стоимость всей партии, ₽','posPurchase','number','');
  const writeoffReason=selectField('Причина списания','posWriteoffReason',[['','Выберите причину'],...stockWriteoffReasons.map(x=>[x,x])]);
  const why=field('Причина / документ','posReason','text','');why.maxLength=220;
  const hint=node('p','', 'pos-note');$('posFields').append(hint);
  function sync(){
   const p=options.find(p=>p.sku===select.value);if(!p)return;
   const m=mode.value,needsCost=p.unit==='pc'&&m==='receipt',current=Number(stockFor(p.sku)?.qty||0),v=n.value===''?null:Number(n.value);
   n.step=p.unit==='pc'?'1':'0.001';n.min=m==='count'?'0':n.step;
   if(m==='writeoff'||m==='transfer')n.max=String(current);else n.removeAttribute('max');
   const label={receipt:'Количество прихода',count:'Фактический остаток',writeoff:'Количество списания',transfer:'Количество перемещения'}[m];
   n.parentElement.firstChild.textContent=label+', '+unit(p.unit);
   c.parentElement.hidden=!needsCost;c.required=needsCost;
   const isWriteoff=m==='writeoff';
   writeoffReason.parentElement.hidden=!isWriteoff;writeoffReason.disabled=!isWriteoff;writeoffReason.required=isWriteoff;
   why.parentElement.firstChild.textContent=isWriteoff?'Комментарий':'Причина / документ';
   why.required=!isWriteoff;why.placeholder=isWriteoff?'Дополнительная информация (необязательно)':'';
   why.maxLength=isWriteoff?220-(writeoffReason.value?writeoffReason.value.length+3:0):220;
   let text='Текущий остаток: '+qty(current)+' '+unit(p.unit);
   if(m==='count'&&v!==null&&Number.isFinite(v))text+=' · '+(v>current?'Излишек ':v<current?'Недостача ':'Расхождений нет ')+qty(Math.abs(v-current))+' '+unit(p.unit);
   if(m==='transfer')text+=' · Получатель: '+target;
   if(p.unit==='ml')text+=' · Себестоимость по технологической карте.';
   hint.textContent=text;
  }
  select.onchange=mode.onchange=writeoffReason.onchange=sync;n.oninput=sync;sync();
 }

 function clearCostSale(){ $('posAtCost').checked=false;$('posSaleComment').value=''; }
 async function pay(){
  if(!ready||busy)return;let payload=pending.get(shop);
  if(!payload){
   if($('posPay').disabled)return;
   if(opts.refreshPricing){let ok=false;busy=true;draw();try{ok=await opts.refreshPricing()}catch{}finally{busy=false;draw()}if(!ok){status('Не удалось проверить актуальные цены выбранного магазина. Повторите попытку.',true);return}if($('posPay').disabled)return;}
   const atCost=$('posAtCost').checked,comment=$('posSaleComment').value.trim(),rows=[...draft().values()];
   if(atCost&&!comment){status('Заполните обязательный комментарий',true);return}
   const total=atCost?Math.round(rows.reduce((sum,p)=>sum+Math.round((p.qty*costFor(p)+Number.EPSILON)*100),0))/100:null;
   if(!confirm((atCost?'Оплата '+money(total)+' по себестоимости получена?':'Оплата '+money(rows.reduce((sum,p)=>sum+Math.round((p.qty*p.price+Number.EPSILON)*100)/100,0))+' получена?')+' Провести продажу и списать остатки?'))return;
   payload={request_id:crypto.randomUUID(),shift_id:state.shift.id,payment:$('posPayment').value,at_cost:atCost,comment:atCost?comment:null,...(atCost?{expected_total:total}:{}),lines:rows.map(p=>({sku:p.sku,qty:p.qty,price:p.price}))};pending.set(shop,payload)
  }
  const source=shop;
  try{
   const r=await write('sale',payload);if(!r.id)throw Error('Нет подтверждения продажи');pending.delete(source);drafts.get(source)?.clear();$('posPayment').value='';clearCostSale();await refresh();status('Чек '+(r.receipt_no||'')+' проведён: '+money(r.total)+(r.at_cost?' · по себестоимости':' · себестоимость '+money(r.cost)));
  }catch(e){
   if(e.message==='Себестоимость изменилась. Обновите чек и проверьте сумму'){pending.delete(source);await refresh();status(e.message,true)}
   else if(visible){status('Продажа не подтверждена: '+e.message+'. Повтор использует тот же идентификатор.',true);draw()}
  }
 }


 // Weekly profit payouts: server-calculated and recorded in the existing cash ledger.

 // Live weekly order list; warehouse forecast stays the single source of quantities.
 const weeklyBuyPane=node('section');weeklyBuyPane.dataset.posPane='weeklybuy';weeklyBuyPane.hidden=true;root.querySelector('[data-pos-pane="purchases"]').after(weeklyBuyPane);
 const cashNav=button('Главная касса',()=>setTab('cash'));cashNav.dataset.posTab='cash';cashNav.setAttribute('aria-pressed','false');root.querySelector('[data-pos-tab="shifts"]').after(cashNav);
 const movementsNav=button('Движения склада',()=>setTab('movements'));movementsNav.dataset.posTab='movements';movementsNav.setAttribute('aria-pressed','false');root.querySelector('[data-pos-tab="assortment"]').after(movementsNav);
 const movementPane=node('section');movementPane.dataset.posPane='movements';movementPane.hidden=true;root.querySelector('[data-pos-pane="stock"]').after(movementPane);movementPane.append($('posHistoryStock'));
 const payoutNav=button('Выплаты ЗП',()=>setTab('payouts'));payoutNav.dataset.posTab='payouts';payoutNav.setAttribute('aria-pressed','false');root.querySelector('[data-pos-tab="finance"]').after(payoutNav);
 const weeklyBuyNav=button('Отчёт закупок',()=>setTab('weeklybuy'));weeklyBuyNav.dataset.posTab='weeklybuy';weeklyBuyNav.setAttribute('aria-pressed','false');root.querySelector('[data-pos-tab="purchases"]').after(weeklyBuyNav);
 const weeklyBuyNotice=node('section',null,'pos-card');weeklyBuyNotice.style.cssText='margin:12px 0;padding:14px';$('posMainCash').after(weeklyBuyNotice);
 let pieceArticles=new Map(),pieceArticleError='',weeklyBuyError='';
 function weeklyBuyDates(){const today=moscowDay(),d=new Date(today+'T12:00:00Z');d.setUTCDate(d.getUTCDate()-((d.getUTCDay()+6)%7));const from=d.toISOString().slice(0,10);d.setUTCDate(d.getUTCDate()+6);return {from,to:d.toISOString().slice(0,10),monday:today===from}}
 function drawWeeklyBuyNotice(){const w=weeklyBuyDates();weeklyBuyNotice.hidden=tab!=='stock'||!w.monday;if(weeklyBuyNotice.hidden)return;weeklyBuyNotice.replaceChildren();const h=node('div',null,'pos-head');h.append(node('strong','Понедельник · пора проверить закупки'),button('Открыть отчёт',()=>setTab('weeklybuy'),false));weeklyBuyNotice.append(h,node('small','Флаконы, упаковка, масла и парфюмерная основа на основании расхода и остатков.'))}
 function weeklyPieceArticle(p){return pieceArticles.get(p.sku)||buyQuotes.get(p.sku)?.article||''}
 function weeklySpiritArticle(){const link=[...buyQuotes.values()].find(x=>x.kind==='spirit');return link?.article||'AC-0441'}
 function weeklyBuyText(rows){const buy=rows.filter(p=>p.buy>0),t=purchaseTotals(rows),w=weeklyBuyDates(),line=p=>p.name+' | артикул: '+(p.rawUnit==='pc'?weeklyPieceArticle(p):p.article||'')+' | '+(p.rawUnit==='pc'?qty(p.buy)+' шт.':qty(p.oilMl)+' мл масла (выход '+qty(p.finishedMl)+' мл духов)')+' | '+(p.budget==null?'цена не подтверждена':money(p.rawUnit==='ml'?p.oilCost:p.budget));
 const section=(name,filter)=>[name,...buy.filter(filter).map(p=>line(p).replace('артикул:  |','артикул: не указан |')),...(buy.some(filter)?[]:['Нет рекомендаций'])].join('\n');
 return ['ОТЧЁТ ЗАКУПОК · '+names[shop],payoutDate(w.from)+' — '+payoutDate(w.to)+' · данные на '+(buyReport?.as_of||moscowDay()),section('ФЛАКОНЫ',p=>p.kind==='bottle'),section('МАСЛА',p=>p.rawUnit==='ml'),section('УПАКОВКА И ПРОЧЕЕ',p=>p.rawUnit==='pc'&&p.kind!=='bottle'),'СПИРТ / ОСНОВА\nАртикул: '+weeklySpiritArticle()+' | '+qty(t.spiritMl)+' мл | '+money(t.spirit),'Известная часть бюджета: '+money(t.known),'Без цены: '+t.unknown+'; без остатка: '+t.stockUnknown+(buyReport?.pending_online?'; есть интернет-заказы без списания':'')].join('\n\n')}
 async function copyWeeklyBuy(){if(!ready||buySource!==shop||!buyReport||buyLoading)return;const value=weeklyBuyText(purchaseRows());try{await navigator.clipboard.writeText(value);status('Отчёт закупок скопирован.')}catch{const t=node('textarea');t.value=value;t.readOnly=true;weeklyBuyPane.append(t);t.select()}}
 function editPieceArticle(p){const source=shop;dialog('Артикул поставщика · '+p.name,async()=>{if(shop!==source)throw Error('Магазин изменился');const value=$('posPieceArticle').value.trim();if(!value||value.length>120)throw Error('Укажите артикул до 120 символов');busy=true;$('posSubmit').disabled=true;try{const result=await opts.db.from('pos_procurement_piece_articles_v1').upsert({shop:source,sku:p.sku,article:value,updated_at:new Date().toISOString()},{onConflict:'shop,sku'});if(result.error)throw Error(result.error.message);pieceArticles.set(p.sku,value);$('posDialog').close();renderWeeklyBuy()}finally{busy=false;$('posSubmit').disabled=false}});if(!$('posDialog').open)return;field('Артикул поставщика','posPieceArticle','text',weeklyPieceArticle(p)).maxLength=120;$('posFields').append(node('p','Внутренний код: '+p.sku+' · '+names[source],'pos-note'))}
 function renderWeeklyBuy(){if(tab!=='weeklybuy')return;weeklyBuyPane.replaceChildren();const w=weeklyBuyDates(),head=node('div',null,'pos-head');head.append(node('h3','Еженедельный отчёт закупок'),button('Обновить',()=>loadPurchases()));head.lastChild.disabled=!ready||buyLoading||busy;weeklyBuyPane.append(head,node('p',names[shop]+' · '+payoutDate(w.from)+' — '+payoutDate(w.to),'pos-note'));
 if(!ready||buySource!==shop||!buyReport){weeklyBuyPane.append(node('p',weeklyBuyError?'Отчёт недоступен: '+weeklyBuyError:buyLoading?'Рассчитываем закупки…':'Дождитесь загрузки кассовой базы.','pos-note'));return}
 const rows=purchaseRows(),buy=rows.filter(p=>p.buy>0),t=purchaseTotals(rows),missing=buy.filter(p=>p.rawUnit==='pc'?!weeklyPieceArticle(p):!p.article).length;
 const summary=node('div',null,'pos-card');summary.append(node('small','Прогноз бюджета · '+(t.unknown||t.stockUnknown||buyReport.pending_online?'известная часть':'план пополнения')),node('h2',money(t.known)),node('small','Данные на '+buyReport.as_of+' · расход за '+buyReport.days+' дней · целевой запас 14 дней'));weeklyBuyPane.append(summary);
 if(t.unknown||t.stockUnknown||missing||buyReport.pending_online||buyQuoteError||pieceArticleError)weeklyBuyPane.append(node('p',[t.unknown?'Без цены: '+t.unknown:'',t.stockUnknown?'Без остатка: '+t.stockUnknown:'',missing?'Без артикула: '+missing:'',buyReport.pending_online?'Есть интернет-заказы без списания':'',buyQuoteError,pieceArticleError].filter(Boolean).join(' · '),'pos-note'));
 const actions=node('div');actions.style.cssText='display:flex;flex-wrap:wrap;gap:8px;margin:12px 0';actions.append(button('Копировать отчёт',copyWeeklyBuy),button('Excel',()=>{try{window.PerfumePOSExcel.downloadPurchases(buy.map(p=>({...p,article:p.rawUnit==='pc'?weeklyPieceArticle(p):p.article})),shop,buyReport.days)}catch(e){status(e.message,true)}}));for(const b of actions.children)b.disabled=buyLoading||busy;weeklyBuyPane.append(actions);
 function section(title,list){const box=node('section',null,'pos-card');box.style.cssText='margin:12px 0;padding:14px';box.append(node('h3',title+' · '+list.length));if(!list.length)box.append(node('p','Нет рекомендаций','pos-note'));for(const p of list){const row=node('div',null,'pos-row'),info=node('div',null,'pos-item');const article=p.rawUnit==='pc'?weeklyPieceArticle(p):p.article;info.append(node('strong',p.name),node('small','Артикул: '+(article||'не указан')));if(p.rawUnit==='ml')info.append(node('small',[p.factory,p.quality].filter(Boolean).join(' · ')),node('small','Потребность '+qty(p.buy)+' мл духов · выход из закупки '+qty(p.finishedMl)+' мл · основа '+qty(p.spiritMl)+' мл'));else {const edit=button(article?'Изменить артикул':'Указать артикул',()=>editPieceArticle(p));edit.disabled=busy||buyLoading||!!pieceArticleError;info.append(edit)}const right=node('div');right.style.cssText='text-align:right;min-width:80px';right.append(node('strong',p.rawUnit==='ml'?qty(p.oilMl)+' мл':qty(p.buy)+' шт.'),node('small',p.rawUnit==='ml'?(p.oilCost==null?'Бюджет не подтверждён':money(p.oilCost)):(p.budget==null?'Цена неизвестна':money(p.budget))));row.append(info,right);box.append(row)}weeklyBuyPane.append(box)}
 section('Купить флаконы',buy.filter(p=>p.kind==='bottle'));section('Купить масло',buy.filter(p=>p.rawUnit==='ml'));section('Купить упаковку и прочее',buy.filter(p=>p.rawUnit==='pc'&&p.kind!=='bottle'));
 const base=node('section',null,'pos-card');base.style.cssText='margin:12px 0;padding:14px';base.append(node('h3','Купить спирт / парфюмерную основу'),node('small','Артикул: '+weeklySpiritArticle()),node('h2',qty(t.spiritMl)+' мл'),node('strong',money(t.spirit)),node('p','Потребность для всего закупаемого масла при концентрации 35% (округление вверх до 10 мл, минимум 30 мл на аромат). Цена 2,50 ₽/мл. Это объём для смешивания, без вычета отдельно не учтённого остатка основы.','pos-note'));weeklyBuyPane.append(base,node('small','Отчёт пересчитывается по актуальным остаткам и расходу всю неделю. Не является оформленным заказом поставщику.'));
 }

 const payoutBox=node('section',null,'pos-card');payoutBox.id='posWeeklyPayout';payoutBox.style.cssText='margin:12px 0 16px;padding:16px';$('posMainCash').after(payoutBox);
 let payoutData=null,payoutWeek=null,payoutSeq=0,payoutLoading=false,payoutError='';
 const payoutPeople=[['artem','Гагарин Артем'],['vadim','Скобенко Вадим']];
 const payoutDate=v=>String(v||'').split('-').reverse().join('.');
 const payoutMove=(v,days)=>{const d=new Date(v+'T12:00:00Z');d.setUTCDate(d.getUTCDate()+days);return d.toISOString().slice(0,10)};
 async function payoutRPC(action,source,extra={}){const r=await opts.db.rpc('perfume_pos_weekly_payout_v1',{p_shop:source,p_action:action,...extra});if(r.error)throw Error(r.error.message);return r.data}
 function resetWeeklyPayout(){payoutSeq++;payoutData=null;payoutWeek=null;payoutLoading=false;payoutError='';}
 async function loadWeeklyPayout(){if(tab!=='payouts'||!visible||!ready||busy||payoutLoading||$('posDialog').open)return;const seq=++payoutSeq,source=shop;let week=payoutWeek;payoutLoading=true;payoutError='';drawWeeklyPayout();try{const d=await payoutRPC('state',source,week?{p_week:week}:{});if(seq!==payoutSeq||source!==shop||!visible)return;if(!d?.week_start)throw Error('Некорректный ответ кассы');payoutData=d;payoutWeek=d.week_start}catch(e){if(seq===payoutSeq&&source===shop){payoutData=null;payoutError=e.message}}finally{if(seq===payoutSeq){payoutLoading=false;drawWeeklyPayout()}}}
 function choosePayoutWeek(week){payoutSeq++;payoutLoading=false;payoutData=null;payoutWeek=week;loadWeeklyPayout()}
 function drawWeeklyPayout(){
  payoutBox.hidden=tab!=='payouts';if(payoutBox.hidden)return;
  payoutBox.replaceChildren();const head=node('div',null,'pos-head');head.append(node('h3','Выплата ЗП · понедельник'));const refreshBtn=button('Обновить',()=>loadWeeklyPayout());refreshBtn.disabled=!ready||payoutLoading||busy;head.append(refreshBtn);payoutBox.append(head);
  const d=payoutData;
  if(!ready||!d){payoutBox.append(node('p',payoutError?'Расчёт недоступен: '+payoutError:payoutLoading?'Загрузка расчёта…':'Дождитесь подключения кассы.','pos-note'));return}
  const nav=node('div');nav.style.cssText='display:flex;align-items:center;justify-content:space-between;gap:8px;margin:6px 0 12px';
  const prev=button('←',()=>choosePayoutWeek(payoutMove(d.week_start,-7))),next=button('→',()=>choosePayoutWeek(payoutMove(d.week_start,7)));prev.setAttribute('aria-label','Предыдущая неделя');next.setAttribute('aria-label','Следующая неделя');prev.disabled=payoutLoading||busy||d.week_start<='2026-12-21';next.disabled=payoutLoading||busy||d.week_start>=d.current_week;nav.append(prev,node('strong',payoutDate(d.week_start)+' — '+payoutDate(d.week_end)),next);payoutBox.append(nav);
  const paid=Number(d.artem_paid||0)+Number(d.vadim_paid||0),due=Number(d.artem_due||0)+Number(d.vadim_due||0),net=d.net_profit==null?null:Number(d.net_profit),enough=net!=null&&net>=paid+due;
  const total=node('div');total.style.cssText='padding:14px;border:1px solid #8885;border-radius:12px;margin-bottom:12px';total.append(node('small',d.complete?'Доступно к выплате по прибыли':'Предварительно к выплате'),node('strong',net==null?'—':money(enough?due:0)));total.lastChild.style.cssText='display:block;font-size:clamp(23px,5vw,32px);margin-top:5px';payoutBox.append(total);
  for(const [label,value] of [['Выручка',money(d.revenue)],['Себестоимость с доставкой',money(d.cost)],['Фиксированные расходы',money(d.fixed_expenses)],['Чистая прибыль',net==null?'—':money(net)],['Уже выплачено',money(paid)]]){const row=node('div',null,'pos-cost');row.append(node('span',label),node('strong',value));payoutBox.append(row)}
  const grid=node('div');grid.style.cssText='display:grid;grid-template-columns:repeat(auto-fit,minmax(140px,1fr));gap:10px;margin:12px 0';
  for(const [key,name] of payoutPeople){const card=node('div');card.style.cssText='border:1px solid #8885;border-radius:12px;padding:12px;min-width:0';const done=d[key+'_paid']!=null,amount=done?Number(d[key+'_paid']):Number(d[key+'_due']||0);card.append(node('strong',name),node('p',net==null&&!done?'—':money(amount)));const b=button(done?'Выплачено':'Выплатить',()=>confirmWeeklyPayout(key,name,amount,d),false);b.classList.add('pos-full');b.disabled=done||!d.is_monday||!enough||amount<=0||payoutLoading||busy||onlineStale||pending.has(shop);card.append(b);grid.append(card)}
  payoutBox.append(grid,node('p',!d.complete?'Текущая неделя: предварительный расчёт по сегодняшний день. Выплата после воскресенья.':!d.is_monday?'Выплаты доступны по понедельникам по московскому времени.':onlineStale?'Обновите интернет-заказы: выплаты заблокированы до синхронизации.':net==null?'Неизвестна себестоимость или доставка: выплаты заблокированы.':!enough?'Прибыль скорректирована; выплаты заблокированы до сверки.':'Поровну, 50/50. Если остаётся лишняя копейка, она остаётся в магазине.','pos-note'));
  payoutBox.append(node('small','Только учёт фактически выданных денег. Наличные или СБП; прибыль не уменьшается повторно. Невыплаченные недели можно открыть стрелками.'));
 }
 function confirmWeeklyPayout(key,name,amount,d){
  if(!ready||busy||onlineStale||payoutLoading||!d.is_monday||amount<=0)return;const source=shop,week=d.week_start;
  dialog('Выплата · '+name,async()=>{
   if(source!==shop||onlineStale)throw Error('Обновите данные магазина');
   const method=$('posPayoutMethod').value;if(!['cash','sbp'].includes(method))throw Error('Выберите способ выплаты');
   if(!$('posPayoutConfirm').checked)throw Error('Подтвердите фактическую выдачу денег');
   busy=true;draw();$('posSubmit').disabled=true;
   try{const r=await payoutRPC('pay',source,{p_week:week,p_person:key,p_payment:method,p_amount:amount});if(!r?.saved)throw Error('Выплата не подтверждена сервером');$('posDialog').close();payoutData=null;status('Выплата зарегистрирована: '+name+' · '+money(r.amount));}
   finally{busy=false;$('posSubmit').disabled=false;draw();if(!$('posDialog').open){await refresh();await loadWeeklyPayout()}}
  });
  if(!$('posDialog').open)return;
  $('posFields').append(node('p',names[source]+' · '+payoutDate(week)+' — '+payoutDate(d.week_end)),node('h3',money(amount)));
  selectField('Способ выплаты','posPayoutMethod',[['','Выберите способ'],['cash','Наличные'],['sbp','СБП']]);
  const label=node('label');label.style.cssText='display:flex;gap:8px;align-items:center';const check=node('input');check.type='checkbox';check.id='posPayoutConfirm';check.style.width='18px';label.append(check,document.createTextNode('Деньги фактически выданы получателю.'));$('posFields').append(label,node('small','Это не банковский перевод: операция только фиксирует выплату в кассе.'));
 }

 const presets=node('div');presets.style.cssText='display:flex;flex-wrap:wrap;gap:6px;margin:10px 0';for(const [label,days] of [['Сегодня',0],['Вчера',1],['7 дней',7],['Месяц',30]])presets.append(button(label,()=>{const today=moscowDay(),d=new Date(today+'T12:00:00Z');d.setUTCDate(d.getUTCDate()-(days===1?1:days===0?0:days-1));$('posReportFrom').value=d.toISOString().slice(0,10);$('posReportTo').value=days===1?$('posReportFrom').value:today;periodReport()}));$('posReportRun').parentElement.insertBefore(presets,$('posReportRun'));
 $('posOpenMix').onclick=()=>setTab('mix');$('posQuery').oninput=renderCatalog;$('posStockQuery').oninput=renderStock;$('posStockFilter').onchange=renderStock;$('posPayment').onchange=renderCart;$('posAtCost').onchange=renderCart;$('posSaleComment').oninput=renderCart;$('posClear').onclick=()=>{if(!busy&&!pending.has(shop)){draft().clear();clearCostSale();renderCart()}};$('posPay').onclick=pay;$('posRefresh').onclick=()=>{refresh();fetchOrders()};$('posShiftAction').onclick=shiftDialog;$('posLoadDay').onclick=loadDayEditor;$('posEditDay').onchange=loadDayEditor;$('posDayEditBtn').onclick=()=>{if(!ready)return;$('posEditDay').value=state?.shift?.operating_day||moscowDay();setTab('shifts')};$('posExpenseAdd').onclick=expenseDialog;$('posReportRun').onclick=periodReport;$('posExcelExport').onclick=exportExcel;$('posCashInBtn').onclick=()=>cashDialog('cash_in');$('posCashOutBtn').onclick=()=>cashDialog('cash_out');$('posJournalRun').onclick=()=>loadJournal();$('posJournalMore').onclick=()=>loadJournal(true);$('posJournalCategory').onchange=()=>loadJournal();$('posJournalFrom').onchange=()=>loadJournal();$('posJournalTo').onchange=()=>loadJournal();$('posJournalQuery').onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();loadJournal()}};$('posAssortRefresh').onclick=loadAssortment;$('posAssortDays').onchange=()=>{assortData=null;renderAssortment();loadAssortment()};$('posAssortMetric').onchange=renderAssortment;$('posAssortQuery').oninput=renderAssortment;$('posAssortFilter').onchange=renderAssortment;$('posBuyRefresh').onclick=loadPurchases;$('posBuyDays').onchange=()=>{buyReport=null;renderPurchases();loadPurchases()};$('posBuyQuery').oninput=renderPurchases;$('posBuyFilter').onchange=renderPurchases;$('posBuyCopy').onclick=copyPurchases;$('posBuyExcel').onclick=exportPurchases;$('posStockAdd').onclick=()=>stockDialog();$('posInventoryStart').onclick=inventoryDialog;$('posInventoryHistory').onclick=inventoryHistory;$('posOrdersRefresh').onclick=fetchOrders;$('posOrderFilter').onchange=renderOrders;$('posDialogClose').onclick=()=>{if(!busy)$('posDialog').close()};$('posDialog').addEventListener('cancel',e=>{if(busy)e.preventDefault()});$('posForm').onsubmit=async e=>{e.preventDefault();if(busy||!dialogAction)return;formStatus('');try{await dialogAction()}catch(e){formStatus(e.message,true)}};for(const b of root.querySelectorAll('[data-pos-tab]'))b.onclick=()=>setTab(b.dataset.posTab);for(const p of bottles)$('posBottles').append(button(p.name.replace('Флакон ',''),()=>addLine(p,1)));
 function show(source,nextWorkspace='cashier'){if(visible&&shop===source){if(workspace!==nextWorkspace)setWorkspace(nextWorkspace);draw();return}resetWeeklyPayout();resetDayEditor();epoch++;ordersEpoch++;loading=false;orderBusy=false;shop=source;visible=true;journalSeq++;journalRows=[];journalSource=null;journalMore=false;journalLoading=false;$('posJournalRun').disabled=false;renderJournal();assortSeq++;assortData=null;assortSource=null;$('posAssortRefresh').disabled=false;renderAssortment();buySeq++;buyReport=null;buySource=null;buyLoading=false;buyQuotes=new Map();buyQuoteError='';pieceArticles=new Map();pieceArticleError='';weeklyBuyError='';clearCostSale();reportSeq++;$('posReportRun').disabled=false;$('posExcelStatus').textContent='';empty($('posPeriodReport'),'Выберите период');state=null;ready=false;onlineReport=null;onlineOrders=null;onlineStock=new Map();onlineStale=true;onlineLastSync=0;$('posPayment').value='';$('posOrdersRefresh').disabled=false;empty($('posOrders'),'Загрузка заказов…');status('Подключение к кассовой базе…');setWorkspace(nextWorkspace);draw();renderOnline();refresh();fetchOrders();if(tab==='finance'){reportDates();periodReport()}}
 function hide(){resetWeeklyPayout();resetDayEditor();visible=false;journalSeq++;journalRows=[];journalSource=null;journalLoading=false;assortSeq++;assortData=null;assortSource=null;buySeq++;buyReport=null;buySource=null;buyLoading=false;buyQuotes=new Map();buyQuoteError='';pieceArticles=new Map();pieceArticleError='';weeklyBuyError='';reportSeq++;epoch++;ordersEpoch++;loading=false;orderBusy=false;state=null;ready=false;onlineReport=null;onlineOrders=null;onlineStock=new Map();onlineStale=true;if($('posDialog').open&&!busy)$('posDialog').close()}
 function reset(){hide();drafts.clear();pending.clear();clearCostSale();$('posPayment').value='';$('posCart').replaceChildren();$('posOrders').replaceChildren();$('posCatalog').replaceChildren()}
 setInterval(()=>{if(visible&&!document.hidden&&!busy&&!$('posDialog').open){if(!root.contains(document.activeElement)||!['INPUT','SELECT','TEXTAREA'].includes(document.activeElement?.tagName))refresh();fetchOrders()}},15000);
 return {show,hide,reset,setWorkspace,updateCatalog:()=>{if(visible)draw()},isBusy:()=>busy||!!$('posDialog').open};
};})();

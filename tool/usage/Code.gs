/**
 * How many people have an app, who uses it, for how long. All in the Google Sheet this is pasted into.
 *
 * Set up, once:
 *  1. Open any Google Sheet. Extensions > Apps Script. Replace what is there with this file. Save.
 *  2. Choose "setup" at the top and press Run. Allow what Google asks. It makes every tab and chart it needs.
 *  3. Deploy > New deployment > Web app. Execute as: Me. Who has access: Anyone. Deploy.
 *  4. Put the link that ends in /exec into env.json (see env.example.json). That file stays out of Git.
 *
 * It looks after itself: a tab that is missing is made again, and a new game gets its own column and
 * a place in the charts. To use it for another project, paste it into another Sheet and change the
 * Settings tab there. Nothing in this file has to change.
 * After a change here: Deploy > Manage deployments > Edit > New version. The link stays the same.
 *
 * Tabs
 *  Dashboard  numbers on the left, charts on the right. Keeps itself up to date.
 *  People     one row for each phone: name, country, Android, version, first and last seen, days, minutes, matches.
 *  Days       one row for each phone and day: minutes, opens, matches, and how often each game.
 *  Ratings    stars, what people wrote, an email if they gave one, and how much they had played: that shows a real player.
 *  Messages   write one, tick Send, and it shows in the app the next time it is open.
 *  Downloads  counted by GitHub, read every hour.
 *  Settings   the name of the app, its GitHub project, the time zone, and which mails you want.
 *
 * Google lets a free account send about 100 mails a day. Near that, the rest wait and come together
 * in one mail an hour.
 */
// What a new Settings tab starts with. Later only the tab counts.
var SETTINGS = [
  ['App', 'Toli', 'Shown in mails and on the dashboard'],
  ['GitHub project', 'KumarDeepak16/toli', 'Owner/name, to count downloads. Empty: no downloads'],
  ['Time zone', 'Asia/Kolkata', 'When a day begins'],
  ['Mail: somebody new', true, 'One for each new person'],
  ['Mail: somebody is back', true, 'Once a day for each person'],
  ['Mail: a rating', true, 'Stars and what they wrote'],
  ['Mail to', '', 'Empty: the owner of this Sheet'],
];
// Nicer names for games. One that is not here gets a column too, under the name the app sends.
var GAMES = { ludo: 'Ludo', ulta: 'Rewind', doodle: 'Doodle', tower: 'Tower', '2048': '2048', hexgl: 'HexGL', maze: 'Maze', bingo: 'Bingo', ttt: 'Tic Tac Toe', rps: 'Stone Paper Scissors', guess: 'Guess the Number' };
var MADE = '1', LIVE = 10, MOST_GAMES = 40; // LIVE: minutes since last seen that count as "now"

var TABS = {
  People: ['ID', 'Name', 'Country', 'Android', 'Version', 'First seen', 'Last seen', 'Days', 'Minutes', 'Opens', 'Matches', 'With friends', 'Stars'],
  // Games follow after these, each when it is first played.
  Days: ['Day', 'Name', 'Country', 'Minutes', 'Opens', 'Matches', 'With friends', 'Key'],
  Ratings: ['When', 'Name', 'Stars', 'What they said', 'Email (if they gave one)', 'Days played', 'Minutes played', 'Matches', 'Version', 'ID'],
  Messages: ['Send', 'Title', 'Text', 'Link (optional)', 'For (empty = everyone, or a name or ID)', 'Seen by', 'ID'],
  Downloads: ['Day', 'Downloads so far', 'New that day'],
  Settings: ['Setting', 'Value', 'What it does'],
};

// ---------------------------------------------------------------- from the app

/** Opening the link in a browser shows that it works, and makes what is missing. */
function doGet() {
  var lock = LockService.getScriptLock();
  if (!lock.tryLock(20000)) return reply_({ ok: false });
  try { ready_(); return reply_({ ok: true, about: set_('App') + ' usage is on' }); } finally { lock.releaseLock(); }
}

function doPost(e) {
  var b;
  try { b = JSON.parse(e.postData.contents); } catch (x) { return reply_({ ok: false }); }
  // Anyone can call this address, so only what looks right gets in.
  if (!b || typeof b.id !== 'string' || !/^[0-9A-Za-z_-]{8,40}$/.test(b.id)) return reply_({ ok: false });
  var lock = LockService.getScriptLock();
  if (!lock.tryLock(20000)) return reply_({ ok: false });
  try {
    ready_();
    var who = { id: b.id, name: text_(b.name, 24) || 'Someone', country: /^[A-Z]{2}$/.test(b.country) ? b.country : '', android: text_(b.android, 8), version: text_(b.version, 12) };
    if (b.rate) rate_(who, b.rate);
    if (b.days) days_(who, b.days);
    return reply_({ ok: true, notes: b.days ? notes_(who, b.got) : [] });
  } finally {
    lock.releaseLock();
  }
}

/** The phone sends what a day adds up to so far, not what is new, so sending it twice changes nothing. */
function days_(who, days) {
  var sheet = tab_('Days'), add = [0, 0, 0, 0, 0], today = Date.now();
  Object.keys(days).slice(0, 14).forEach(function (day) {
    var d = days[day], m = /^(\d{4})-(\d\d)-(\d\d)$/.exec(day);
    if (!m || !d) return;
    var date = Utilities.parseDate(day, set_('Time zone'), 'yyyy-MM-dd'), age = (today - date.getTime()) / 864e5;
    if (age > 40 || age < -1.5) return;
    var games = d.games || {}, per = [], all = 0;
    Object.keys(games).slice(0, MOST_GAMES).forEach(function (k) {
      var n = num_(games[k], 500), at = n ? column_(sheet, k) : 0;
      all += n;
      if (at) per[at - 1] = (per[at - 1] || 0) + n;
    });
    for (var i = 0; i < per.length; i++) per[i] = per[i] || 0;
    var now = [Math.round(num_(d.secs, 86400) / 6) / 10, num_(d.opens, 500), all, Math.min(all, num_(d.friends, 500))];
    var key = day + ' ' + who.id, row = find_(sheet, TABS.Days.length, key), line = [date, who.name, who.country].concat(now, [key], per);
    var had = row ? sheet.getRange(row, 4, 1, 4).getValues()[0] : [0, 0, 0, 0];
    // A phone that lost its memory of today never makes the numbers smaller.
    if (row && now[0] < had[0]) return;
    if (row) sheet.getRange(row, 1, 1, line.length).setValues([line]); else sheet.appendRow(line);
    add[0] += row ? 0 : 1;
    now.forEach(function (n, i) { add[i + 1] += n - Number(had[i] || 0); });
  });
  person_(who, add);
}

/** Which place among the games of Days [kind] has, counted from 1. A new one gets the next free column. 0 when there is no room. */
function column_(sheet, kind) {
  var first = TABS.Days.length + 1, n = Math.max(0, sheet.getLastColumn() - first + 1), heads = n ? sheet.getRange(1, first, 1, n).getValues()[0].map(String) : [];
  // Anyone can send a name, so it has to look like one.
  if (!/^[a-z0-9_-]{2,20}$/i.test(kind)) return 0;
  var name = GAMES.hasOwnProperty(kind) ? GAMES[kind] : kind, at = heads.indexOf(name) + 1;
  if (at || n >= MOST_GAMES) return at;
  if (sheet.getMaxColumns() < first + n) sheet.insertColumnAfter(sheet.getMaxColumns());
  head_(sheet.getRange(1, first + n, 1, 1).setNumberFormat('@').setValues([[name]]));
  dashboard_(book_());
  return n + 1;
}

/** To you. A mail that fails never costs any numbers. */
function mail_(subject, text) {
  try {
    var store = PropertiesService.getScriptProperties(), wait = store.getProperty('mail') || '';
    if (MailApp.getRemainingDailyQuota() > 15) return void MailApp.sendEmail(me_(), subject, text + '\n\n' + book_().getUrl());
    // A property holds 9 KB.
    if (wait.length < 7000) store.setProperty('mail', wait + subject + '\n');
  } catch (x) { console.error(x); }
}

function me_() { return String(set_('Mail to')).trim() || Session.getEffectiveUser().getEmail(); }

/** What had to wait, in one mail. */
function waiting_() {
  var store = PropertiesService.getScriptProperties(), wait = store.getProperty('mail');
  if (!wait || MailApp.getRemainingDailyQuota() < 1) return;
  MailApp.sendEmail(me_(), set_('App') + ': ' + (wait.split('\n').length - 1) + ' more', wait);
  store.deleteProperty('mail');
}

function hourly() {
  ready_();
  try { waiting_(); } finally { downloads(); }
}

function person_(who, add) {
  var sheet = tab_('People'), row = find_(sheet, 1, who.id), now = new Date();
  var about = who.name + (who.country ? ', ' + who.country : '') + ', Android ' + who.android + ', ' + set_('App') + ' ' + who.version;
  if (!row) {
    sheet.appendRow([who.id, who.name, who.country, who.android, who.version, now, now].concat(add, ['']));
    if (set_('Mail: somebody new')) mail_(set_('App') + ': ' + who.name + ' is new', about + '\nPeople so far: ' + (sheet.getLastRow() - 1));
    return;
  }
  var old = sheet.getRange(row, 1, 1, 12).getValues()[0];
  var sums = add.map(function (n, i) { return Math.round((Number(old[7 + i] || 0) + n) * 10) / 10; });
  sheet.getRange(row, 2, 1, 11).setValues([[who.name, who.country || old[2], who.android, who.version, old[5], now].concat(sums)]);
  // A first open of the day, not each of them.
  if (add[0] > 0 && set_('Mail: somebody is back')) mail_(set_('App') + ': ' + who.name + ' is back', about + '\nDays: ' + sums[0] + ', minutes: ' + sums[1] + ', matches: ' + sums[3]);
}

function rate_(who, r) {
  var stars = num_(r.stars, 5);
  if (!stars) return;
  var p = tab_('People'), at = find_(p, 1, who.id), did = at ? p.getRange(at, 8, 1, 4).getValues()[0] : ['', '', '', ''];
  var mail = text_(r.email, 80), sheet = tab_('Ratings'), row = find_(sheet, 10, who.id);
  var line = [new Date(), who.name, stars, text_(r.text, 500), /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(mail) ? mail : '', did[0], did[1], did[3], who.version, who.id];
  if (row) sheet.getRange(row, 1, 1, line.length).setValues([line]); else sheet.appendRow(line);
  if (set_('Mail: a rating')) mail_(set_('App') + ': ' + stars + ' of 5 from ' + who.name, (line[3] || 'No words') + '\n' + (line[4] || 'No email') + '\nDays: ' + did[0] + ', minutes: ' + did[1] + ', matches: ' + did[3]);
  if (at) p.getRange(at, 13).setValue(stars);
}

/** Messages with a tick that are for this person. [got] are those the phone has shown since the last time. */
function notes_(who, got) {
  var sheet = tab_('Messages'), n = sheet.getLastRow() - 1, out = [];
  if (n < 1) return out;
  sheet.getRange(2, 1, n, 7).getValues().forEach(function (r, i) {
    if (Array.isArray(got) && r[6] && got.indexOf(r[6]) >= 0) sheet.getRange(i + 2, 6).setValue(Number(r[5] || 0) + 1);
    var to = String(r[4]).trim().toLowerCase();
    if (r[0] !== true || !String(r[2]).trim() || to && to !== who.id.toLowerCase() && to !== who.name.toLowerCase()) return;
    if (!r[6]) { r[6] = Utilities.getUuid().slice(0, 8); sheet.getRange(i + 2, 7).setNumberFormat('@').setValue(r[6]); }
    out.push({ id: String(r[6]), title: String(r[1]).slice(0, 60), text: String(r[2]).slice(0, 300), link: /^https:\/\//.test(r[3]) ? String(r[3]) : '' });
  });
  return out.slice(-5);
}

function reply_(o) { return ContentService.createTextOutput(JSON.stringify(o)).setMimeType(ContentService.MimeType.JSON); }
/** Text that can never be taken for a formula. */
function text_(v, max) { return typeof v === 'string' ? v.replace(/[\u0000-\u001f]/g, ' ').replace(/^[\s=+\-@']+/, '').slice(0, max) : ''; }
function num_(v, max) { return typeof v === 'number' && isFinite(v) ? Math.min(max, Math.max(0, Math.floor(v))) : 0; }
function tab_(name) { return book_().getSheetByName(name); }
function head_(range) { return range.setFontWeight('bold').setBackground('#15141b').setFontColor('#ffffff'); }

var book, settings;
/** The Sheet this script lives in. Started on its own, without one, it makes a Sheet in your Drive and keeps to it. */
function book_() {
  if (book) return book;
  book = SpreadsheetApp.getActiveSpreadsheet();
  if (book) return book;
  var store = PropertiesService.getScriptProperties(), id = store.getProperty('book');
  book = id ? SpreadsheetApp.openById(id) : SpreadsheetApp.create(SETTINGS[0][1] + ' usage');
  if (!id) store.setProperty('book', book.getId());
  return book;
}
/** A value from the Settings tab, or what it starts with when the row is gone. */
function set_(name) {
  if (!settings) {
    settings = {};
    SETTINGS.forEach(function (x) { settings[x[0]] = x[1]; });
    var s = tab_('Settings'), n = s ? s.getLastRow() - 1 : 0;
    if (n > 0) s.getRange(2, 1, n, 2).getValues().forEach(function (x) { if (settings.hasOwnProperty(x[0])) settings[x[0]] = x[1]; });
  }
  return settings[name];
}
/** Makes everything on the first call, and again whatever somebody deleted. */
function ready_() {
  var made = PropertiesService.getScriptProperties().getProperty('made') === MADE;
  if (made && Object.keys(TABS).concat('Dashboard').every(tab_)) return;
  setup();
}
function find_(sheet, col, text) {
  var n = sheet.getLastRow() - 1;
  if (n < 1) return 0;
  var hit = sheet.getRange(2, col, n, 1).createTextFinder(text).matchEntireCell(true).matchCase(true).findNext();
  return hit ? hit.getRow() : 0;
}

// ---------------------------------------------------------------- downloads, every hour

function downloads() {
  var all = 0, repo = String(set_('GitHub project')).trim(), ZONE = set_('Time zone');
  if (!repo) return;
  for (var page = 1; page < 6; page++) {
    var list = JSON.parse(UrlFetchApp.fetch('https://api.github.com/repos/' + repo + '/releases?per_page=100&page=' + page).getContentText());
    list.forEach(function (r) { r.assets.forEach(function (a) { if (/\.apk$/.test(a.name)) all += a.download_count; }); });
    if (list.length < 100) break;
  }
  var sheet = tab_('Downloads'), n = sheet.getLastRow(), today = Utilities.formatDate(new Date(), ZONE, 'yyyy-MM-dd');
  var last = n > 1 ? sheet.getRange(n, 1, 1, 3).getValues()[0] : null;
  if (last && Utilities.formatDate(last[0], ZONE, 'yyyy-MM-dd') === today) return void sheet.getRange(n, 2, 1, 2).setValues([[all, last[2] + all - last[1]]]);
  sheet.appendRow([Utilities.parseDate(today, ZONE, 'yyyy-MM-dd'), all, last ? all - last[1] : 0]);
}

// ---------------------------------------------------------------- set up. Run again any time: data stays, the dashboard is made new

function onOpen() {
  SpreadsheetApp.getUi().createMenu('Usage').addItem('Set up, or repair', 'setup').addItem('Count downloads now', 'downloads').addToUi();
}

function setup() {
  var ss = book_();
  // In a Sheet that is already in use, a tab of yours with one of our names is left alone.
  if (!PropertiesService.getScriptProperties().getProperty('made')) Object.keys(TABS).concat('Dashboard').forEach(function (name) {
    var s = ss.getSheetByName(name), ours = name === 'Dashboard' ? set_('App') : TABS[name][0];
    if (s && s.getLastRow() > 0 && String(s.getRange(1, 1, 1, 1).getValues()[0][0]) !== ours) throw new Error('This Sheet already has a tab called "' + name + '". Rename it, then run setup again.');
  });
  ss.setSpreadsheetLocale('en_US');
  ss.setRecalculationInterval(SpreadsheetApp.RecalculationInterval.MINUTE);
  Object.keys(TABS).forEach(function (name) {
    var s = ss.getSheetByName(name) || ss.insertSheet(name, ss.getNumSheets()), head = TABS[name];
    head_(s.getRange(1, 1, 1, head.length).setValues([head]));
    s.setFrozenRows(1);
  });
  // Your own settings stay. Only missing rows are added.
  var opts = tab_('Settings'), have = opts.getLastRow() > 1 ? opts.getRange(2, 1, opts.getLastRow() - 1, 1).getValues().map(function (x) { return x[0]; }) : [];
  SETTINGS.forEach(function (x) {
    if (have.indexOf(x[0]) >= 0) return;
    opts.appendRow(x);
    if (x[1] === true) opts.getRange(opts.getLastRow(), 2).setDataValidation(SpreadsheetApp.newDataValidation().requireCheckbox().build());
  });
  [200, 220, 380].forEach(function (w, i) { opts.setColumnWidth(i + 1, w); });
  settings = null;
  ss.setSpreadsheetTimeZone(set_('Time zone'));
  tab_('People').getRange('A2:A').setNumberFormat('@');
  tab_('People').getRange('F2:G').setNumberFormat('d mmm yyyy, h:mm am/pm');
  tab_('Days').getRange('A2:A').setNumberFormat('ddd, d mmm yyyy');
  tab_('Days').hideColumns(TABS.Days.length);
  tab_('Ratings').getRange('A2:A').setNumberFormat('d mmm yyyy, h:mm am/pm');
  tab_('Downloads').getRange('A2:A').setNumberFormat('ddd, d mmm yyyy');
  tab_('Messages').getRange('A2:A200').setDataValidation(SpreadsheetApp.newDataValidation().requireCheckbox().build());
  tab_('Messages').setColumnWidth(3, 360);
  // Last seen: green now, yellow today.
  var seen = tab_('People').getRange('G2:G'), rule = function (f, c) { return SpreadsheetApp.newConditionalFormatRule().whenFormulaSatisfied(f).setBackground(c).setRanges([seen]).build(); };
  tab_('People').setConditionalFormatRules([rule('=AND($G2<>"",$G2>NOW()-' + LIVE + '/1440)', '#b7ecd0'), rule('=AND($G2<>"",$G2>=TODAY())', '#ffeeb8')]);
  dashboard_(ss);
  ScriptApp.getProjectTriggers().forEach(function (t) { if (t.getHandlerFunction() === 'hourly') ScriptApp.deleteTrigger(t); });
  ScriptApp.newTrigger('hourly').timeBased().everyHours(1).create();
  PropertiesService.getScriptProperties().setProperty('made', MADE);
  // GitHub may be busy. The next hour tries again.
  try { downloads(); } catch (x) { console.error(x); }
}

function dashboard_(ss) {
  var s = ss.getSheetByName('Dashboard') || ss.insertSheet('Dashboard', 0), i;
  s.getCharts().forEach(function (c) { s.removeChart(c); });
  s.clear();
  s.setHiddenGridlines(true);
  s.getRange('A1').setValue(set_('App')).setFontSize(22).setFontWeight('bold');
  var people = 'COUNTA(People!A2:A)', cards = [
    ['Downloads', '=MAX(0,Downloads!B2:B)', '0'],
    ['People who opened it', '=' + people, '0'],
    ['Playing right now', '=COUNTIF(People!G2:G,">"&(NOW()-' + LIVE + '/1440))', '0'],
    ['People today', '=COUNTIF(Days!A2:A,TODAY())', '0'],
    ['People in 7 days', '=COUNTIF(People!G2:G,">"&(NOW()-7))', '0'],
    ['People in 30 days', '=COUNTIF(People!G2:G,">"&(NOW()-30))', '0'],
    ['Came back on another day', '=IFERROR(COUNTIF(People!H2:H,">1")/' + people + ',0)', '0%'],
    ['Minutes a day, each', '=IFERROR(AVERAGE(Days!D2:D),0)', '0.0'],
    ['Matches', '=SUM(Days!F2:F)', '0'],
    ['Matches with friends', '=IFERROR(SUM(Days!G2:G)/SUM(Days!F2:F),0)', '0%'],
    ['Rating', '=IFERROR(AVERAGE(Ratings!C2:C),0)', '0.0'],
  ];
  s.getRange(3, 1, cards.length, 2).setValues(cards.map(function (c) { return [c[0], c[1]]; })).setBackground('#f1f1f6').setFontSize(12);
  s.getRange(3, 2, cards.length, 1).setNumberFormats(cards.map(function (c) { return [c[2]]; })).setFontWeight('bold').setFontSize(14).setHorizontalAlignment('right');

  var top = 16, days = 30, rows = [], head = function (r, c, names) { head_(s.getRange(r, c, 1, names.length).setValues([names])); };
  head(top, 1, ['Day', 'People', 'New people', 'Minutes', 'Matches', 'Downloads']);
  for (i = 0; i < days; i++) {
    var r = top + 1 + i;
    rows.push(['=TODAY()-' + (days - 1 - i), '=COUNTIF(Days!A$2:A,A' + r + ')', '=COUNTIFS(People!F$2:F,">="&A' + r + ',People!F$2:F,"<"&A' + r + '+1)', '=SUMIF(Days!A$2:A,A' + r + ',Days!D$2:D)', '=SUMIF(Days!A$2:A,A' + r + ',Days!F$2:F)', '=SUMIF(Downloads!A$2:A,A' + r + ',Downloads!C$2:C)']);
  }
  s.getRange(top + 1, 1, days, 6).setValues(rows);
  s.getRange(top + 1, 1, days, 1).setNumberFormat('d mmm').setHorizontalAlignment('left');
  s.getRange(top + 1, 2, days, 5).setNumberFormat('0');

  var g = top + days + 2;
  head(g, 1, ['Game', 'Matches']);
  // As many as have been played so far.
  var d = ss.getSheetByName('Days'), first = TABS.Days.length + 1, games = Math.max(0, d.getLastColumn() - first + 1);
  for (i = 0; i < games; i++) { var c = letter_(first + i); rows[i] = ['=Days!' + c + '1', '=SUM(Days!' + c + '2:' + c + ')']; }
  if (games) s.getRange(g + 1, 1, games, 2).setValues(rows.slice(0, games));
  head(g, 4, ['Country', 'People']);
  s.getRange(g + 1, 4).setFormula('=IFERROR(QUERY(People!C2:C,"select C, count(C) where C <> \'\' group by C order by count(C) desc limit 11 label count(C) \'\'",0),"")');

  var chart = function (type, title, data, row, col, color, wide) {
    var c = s.newChart().setChartType(type).setNumHeaders(1).setPosition(row, col, 0, 0)
      .setOption('title', title).setOption('width', wide || 480).setOption('height', 270).setOption('legend', { position: 'none' }).setOption('colors', [color]);
    data.forEach(function (a) { c.addRange(s.getRange(a)); });
    s.insertChart(c.build());
  };
  var T = Charts.ChartType, end = top + days, day = 'A' + top + ':A' + end, of = function (l) { return [day, l + top + ':' + l + end]; };
  chart(T.AREA, 'People each day', of('B'), 2, 8, '#3b78ff', 970);
  chart(T.COLUMN, 'New people', of('C'), 16, 8, '#22b573');
  chart(T.COLUMN, 'Downloads', of('F'), 16, 13, '#8b63f5');
  chart(T.AREA, 'Minutes played', of('D'), 30, 8, '#f7508f');
  chart(T.COLUMN, 'Matches', of('E'), 30, 13, '#ffb020');
  chart(T.BAR, 'Which game', ['A' + g + ':B' + (g + Math.max(1, games))], 44, 8, '#ff6040');
  chart(T.BAR, 'Where they are', ['D' + g + ':E' + (g + 11)], 44, 13, '#45b8f5');
  s.setColumnWidth(1, 210);
  for (i = 2; i < 7; i++) s.setColumnWidth(i, 86);
}
function letter_(n) { return n > 26 ? letter_(Math.floor((n - 1) / 26)) + letter_((n - 1) % 26 + 1) : String.fromCharCode(64 + n); }

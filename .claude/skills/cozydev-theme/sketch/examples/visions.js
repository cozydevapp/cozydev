// The forest theme's three visions for Checkpoint 1, second round (2026-11-14): what index.html shows.
const figs = (dir, L, cap) => [
  {label: L + "1", src: dir + "/day.mp4", rim: "day", caption: "Dag, i rörelse."},
  {label: L + "2", src: dir + "/dusk.mp4", rim: "dusk", caption: "Skymning, Claude frågar: " + cap.asking},
  {label: L + "3", src: dir + "/night.png", rim: "night", caption: "Natt, inget väntar."},
  {label: L + "4", src: dir + "/night-done.png", rim: "night", caption: "Natt, Claude är klar: " + cap.done},
  {label: L + "5", src: dir + "/morning.png", rim: "day", caption: "Morgon i september."},
  {label: L + "6", src: dir + "/full-dusk-asking.png", rim: "dusk", full: true, caption: "Helskärm (1512 × 982), skymning. Nedskalad till sidans bredd."},
];
const PAGE = {
  title: "Skogstemat: tre visioner, omgång 2",
  tab: "Skogen",
  lead: [
    "Temat har remsan till höger, som fyren, och texten har resten. I ett fönster på 960 punkter slutar texten 240 punkter från högerkanten; i helskärm vid 120 kolumner. Allt motiv står i remsan, och marken slutar i en sned kant med en smal halvtonsfrans mot diset.",
    "Texten på bilderna är lagd av sidan, inte av appen: samma bredd, storlek och färger, med en ungefärlig kant runt bokstäverna. Byt mellan full text, tom terminal och ingen text med knapparna.",
  ],
  visions: [
    {id: "a", name: "A · Gläntan", sub: "stugan på udden",
      text: "En röd stuga med torvtak på en udde i en tjärn. Storgranar står bakom den, en tall lutar ut över vattnet, och bortre strandens skog löses upp i diset. Vänster om udden är det bara vatten, dis och himmel.",
      points: ["<b>Han bor</b> på verandan. Bryggan, vedtraven och huggkubben finns för senare.", "<b>Det som lyser</b> är stugans fönster.", "<b>Vattnet</b> är motorns eget och tonar ut mot texten av sig självt, som Lighthouses hav."],
      figures: figs("glanta", "A", {asking: "fönstret lyser orange.", done: "fönstret lyser vitt."})},
    {id: "b", name: "B · Deepwood", sub: "gammelskogen",
      text: "Gammelskogen står i remsan: hans jättegran med dörr mellan rötterna, runt fönster, balkong och kaminrör, en gran till vid kanten och en bakom. Längre in står stammarna i tre led som blir blekare och löses upp i diset, det bortersta längst in under texten.",
      points: ["<b>Han bor</b> i jättegranen: tickor som trappsteg upp till balkongen.", "<b>Det som lyser</b> är det runda fönstret i stammen.", "<b>Himlen</b> är öppen över texten, så sol, måne och moln syns. Bara till höger sluter sig kronorna."],
      figures: figs("deepwood", "B", {asking: "det runda fönstret lyser.", done: "fönstret lyser vitt."})},
    {id: "c", name: "C · Dimman", sub: "utkiken",
      text: "Ett utkikstorn av timmer på en klippa till höger. Nedanför går åsarna bort och löses upp i dimman, de blekaste längst in under texten. Resten är himmel.",
      points: ["<b>Han bor</b> på tornets däck, med stuga, stege och räcke.", "<b>Det som lyser</b> är signallyktan på masten. Han står under den med armarna uppe.", "<b>Närmast Lighthouse</b> i uppbyggnad, och den som tar minst plats under texten."],
      figures: figs("dimman", "C", {asking: "lyktan lyser orange.", done: "lyktan lyser vitt."})},
  ],
  numbers: {
    head: ["", "A · Gläntan", "B · Deepwood", "C · Dimman"],
    rows: [
      ["Kostnad mot Lighthouse (tak 1,25)", "1,17–1,22 ×", "1,12–1,13 ×", "1,10–1,16 ×"],
      ["Lager av 16", "16", "15", "15"],
      ["Former av 16 384", "1 293", "771", "899"],
      ["Textens kontrast (R1)", "håller, grå text varnar", "håller, grå text varnar", "håller, grå text varnar"],
      ["Larmets ljus (A1–A3)", "håller", "håller", "håller"],
      ["<code>check</code> FAIL", "M2, 199 pixlar", "M2, 14 pixlar", "M2, 130 pixlar"],
    ],
  },
  notes: [
    "<b>Det här är skisser.</b> M2-felen är tunna spetsar som blir halvgenomskinliga pixlar. De rättas när temat byggs.",
    "Kostnaden är mätt två till tre gånger per vision, på nätström, med textens kant vid 720. Gubben har bara två platser i varje skiss, och regn, storm och snö är inte sedda. Inget är sett i den riktiga appen.",
    "<b>Valet blev B</b> (2026-11-14): \"Alla har sin charm men jag lutar kanske mer mot B\", sedan \"Låt oss köra på B\".",
  ],
};

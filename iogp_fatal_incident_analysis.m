%% AI-Based Analysis of Oil and Gas Fatal Incident Reports
% MATLAB and Simulink Challenge Project 260
%
% Data: IOGP Report 2025sf, "Safety performance indicators – 2025 data: Fatal
% incident reports" (June 2026), © International Association of Oil & Gas
% Producers (IOGP). Free download from the IOGP bookstore.
%
% Workflow: PDF -> incident table -> text cleaning -> visualisation ->
% keyword classification -> People (ACTS) vs Process (CONDITIONS) attribution
% -> export.
%
% Requires: MATLAB R2021a or newer, Text Analytics Toolbox.
% Optional: Statistics and Machine Learning Toolbox (confusionchart).
%
% To submit as a Live Script: right-click this file in the Current Folder
% browser > Open as Live Script, run it, then Live Editor > Export > PDF.

clear; clc; close all;

pdfFile = "2025sf.pdf";          % IOGP fatal incident report
outDir  = "results";
if ~isfolder(outDir); mkdir(outDir); end

% Official totals published by IOGP for 2025, used to validate the parser
expectedIncidents = 40;
expectedDeaths    = 52;

%% 1. Load the report and inspect the text
% extractFileText returns the whole PDF as one string. Page headers, page
% numbers and region headings are mixed into the text, and some section
% labels run on from the previous line (e.g. "Time in service: NARRATIVE:"),
% so the parser below splits on the labels themselves, not on line breaks.

rawText = extractFileText(pdfFile);
fprintf("Extracted %d characters from %s\n", strlength(rawText), pdfFile);
firstDate = strfind(rawText, "DATE:");
disp(extractBetween(rawText, firstDate(1), firstDate(1) + 600) + "...");

%% 2. Extract one row per incident
% Each record starts at "DATE:". The region and onshore/offshore heading
% above it is carried down as two extra columns. Causal factors are split
% into individual PEOPLE (ACTS) and PROCESS (CONDITIONS) entries.

[T, F] = parseIOGPReport(rawText);

nInc = height(T);
nDeaths = sum(T.Deaths);
fprintf("\nParsed %d incidents, %d fatalities (IOGP reports %d and %d)\n", ...
        nInc, nDeaths, expectedIncidents, expectedDeaths);
if nInc ~= expectedIncidents || nDeaths ~= expectedDeaths
    warning("Totals do not match the IOGP report. Check the parser before continuing.");
else
    fprintf("Totals match the published report.\n");
end

% Report any fields the parser could not read
checkVars = ["Country","Cause","Activity","PrimaryRule","Narrative"];
for v = checkVars
    nEmpty = sum(strlength(T.(v)) == 0);
    if nEmpty > 0
        warning("%d incidents have an empty %s field.", nEmpty, v);
        T.(v)(strlength(T.(v)) == 0) = "Unknown";
    end
end

% Short labels for charts
T.CauseShort    = shortCause(T.Cause);
T.ActivityShort = shortActivity(T.Activity);

disp(head(T(:, ["Date","Country","Location","Deaths","CauseShort","ActivityShort"]), 10));

%% 3. Clean the narrative text
% Lowercase, remove numbers, stop words and punctuation, lemmatise, drop
% short words. A small list of domain words that appear in almost every
% narrative (e.g. "contractor", "fatal") is also removed so the charts
% show what happened rather than who reported it.

domainStopWords = ["ip","ips","injured","injury","person","personnel","contractor", ...
    "employee","worker","fatal","fatality","fatally","incident","result", ...
    "approximately","hrs","hour","sustain","declare","die","dead","hospital","injure", ...
    "deceased","later","company"];
docs = preprocessNarratives(T.Narrative, domainStopWords);

bag = bagOfWords(docs);
bag = removeInfrequentWords(bag, 1);      % drop words used only once
fprintf("Vocabulary after cleaning: %d words across %d narratives\n", bag.NumWords, bag.NumDocuments);

%% 4. Visualise the data
%% 4a. Word cloud and top words of all narratives

fig = figure("Color","w","Position",[100 100 1200 450]);
tl = tiledlayout(fig, 1, 2, "TileSpacing","compact");
wc = wordcloud(tl, bag); wc.Layout.Tile = 1; wc.Title = "All 2025 fatal incident narratives";
nexttile(tl, 2);
topW = topkwords(bag, 15);
barh(categorical(topW.Word, flip(topW.Word)), topW.Count);
xlabel("Occurrences"); title("Top 15 words"); grid on;
saveFig(fig, outDir, "01_wordcloud_topwords");
say("FIG 1: The most frequent words are ""%s"", ""%s"" and ""%s"". The narratives describe " + ...
        "equipment, places and the emergency response far more than why the worker was exposed.\n", ...
        topW.Word(1), topW.Word(2), topW.Word(3));

%% 4b. Word clouds for the four most common causes

causeCounts = groupcounts(T, "CauseShort");
causeCounts = sortrows(causeCounts, "GroupCount", "descend");
topCauses = causeCounts.CauseShort(1:4);
fig = figure("Color","w","Position",[100 100 1100 750]);
for k = 1:4
    idx = T.CauseShort == topCauses(k);
    subplot(2, 2, k);
    wordcloud(docs(idx), "Title", sprintf("%s (%d incidents)", topCauses(k), sum(idx)));
end
saveFig(fig, outDir, "02_wordclouds_by_cause");
say("FIG 2: Each cause has its own vocabulary (e.g. pipe/elevator for dropped objects, " + ...
        "line/vehicle for struck by), which is what makes keyword classification possible.\n");

%% 4c. Fatalities by cause and by activity (sorted)

byCause = groupsummary(T, "CauseShort", "sum", "Deaths");
byCause = sortrows(byCause, "sum_Deaths", "ascend");
byAct = groupsummary(T, "ActivityShort", "sum", "Deaths");
byAct = sortrows(byAct, "sum_Deaths", "ascend");

fig = figure("Color","w","Position",[100 100 1200 450]);
tl = tiledlayout(fig, 1, 2, "TileSpacing","compact");
nexttile(tl);
barh(categorical(byCause.CauseShort, byCause.CauseShort), byCause.sum_Deaths);
xlabel("Fatalities"); title("Fatalities by cause"); grid on;
nexttile(tl);
barh(categorical(byAct.ActivityShort, byAct.ActivityShort), byAct.sum_Deaths);
xlabel("Fatalities"); title("Fatalities by activity"); grid on;
saveFig(fig, outDir, "03_fatalities_by_cause_activity");
say("FIG 3: ""%s"" (%d deaths) is the deadliest cause and ""%s"" (%d deaths) the deadliest activity.\n", ...
        byCause.CauseShort(end), byCause.sum_Deaths(end), byAct.ActivityShort(end), byAct.sum_Deaths(end));

%% 4d. Heatmap: cause against activity

fig = figure("Color","w","Position",[100 100 1000 600]);
H = table(categorical(T.ActivityShort), categorical(T.CauseShort), T.Deaths, ...
          'VariableNames', {'Activity','Cause','Deaths'});
h = heatmap(fig, H, "Activity", "Cause", "ColorVariable", "Deaths", "ColorMethod", "sum");
h.Title = "Fatalities: cause vs activity"; h.XLabel = "Activity"; h.YLabel = "Cause";
h.MissingDataColor = [1 1 1]; h.Colormap = parula;
saveFig(fig, outDir, "04_heatmap_cause_activity");
[~, iMax] = max(h.ColorDisplayData(:));
[r, c] = ind2sub(size(h.ColorDisplayData), iMax);
say("FIG 4: The largest single cell is ""%s"" during ""%s"" (%d deaths); " + ...
        "most cells are empty, so each cause is tied to a few activities.\n", ...
        h.YDisplayData{r}, h.XDisplayData{c}, h.ColorDisplayData(r,c));

%% 4e. Map of fatalities by country

G = groupsummary(T, "Country", "sum", "Deaths");
G = renamevars(G, "sum_Deaths", "Deaths");
[lat, lon] = countryCoords(G.Country);
G.Lat = lat; G.Lon = lon;
missing = isnan(G.Lat);
if any(missing)
    warning("No coordinates for: %s", strjoin(G.Country(missing), ", "));
end
G = G(~missing, :);
fig = figure("Color","w","Position",[100 100 1100 550]);
gb = geobubble(fig, G, "Lat", "Lon", "SizeVariable", "Deaths");
gb.Title = "2025 fatalities by country"; gb.SizeLegendTitle = "Fatalities";
saveFig(fig, outDir, "05_map_by_country");
G = sortrows(G, "Deaths", "descend");
say("FIG 5: Fatalities were spread over %d countries; %s (%d) and %s (%d) had the most.\n", ...
        height(G), G.Country(1), G.Deaths(1), G.Country(2), G.Deaths(2));

%% 4f. Onshore vs offshore by region (stacked)

regions = unique(T.Region, "stable");
locs = ["Onshore","Offshore"];
M = zeros(numel(regions), 2);
for i = 1:numel(regions)
    for j = 1:2
        M(i,j) = sum(T.Deaths(T.Region == regions(i) & T.Location == locs(j)));
    end
end
fig = figure("Color","w","Position",[100 100 1000 450]);
barh(categorical(regions, regions), M, "stacked");
legend(locs, "Location","southeast"); xlabel("Fatalities"); grid on;
title("Fatalities by region: onshore vs offshore");
saveFig(fig, outDir, "06_region_onshore_offshore");
say("FIG 6: %d of %d deaths (%.0f%%) were onshore.\n", sum(M(:,1)), sum(M(:)), 100*sum(M(:,1))/sum(M(:)));

%% 5. Classify by keyword and measure how well it works
% Each narrative is assigned a cause by the first matching keyword rule
% (rules are checked in order, most specific first). Version 1 uses raw
% narratives. Version 2 first removes three phrases found to cause false
% matches in version 1.
% Note: the rules were developed on these same 40 narratives, so the
% accuracy is optimistic. It shows where keywords fail, not how well they
% would generalise to a new year.

rules = keywordRules();
pred1 = keywordClassify(T.Narrative, rules, false);
pred2 = keywordClassify(T.Narrative, rules, true);
acc1 = mean(pred1 == T.Cause); acc2 = mean(pred2 == T.Cause);
fprintf("\nKeyword classifier accuracy: v1 %.1f%% (%d/%d), v2 %.1f%% (%d/%d)\n", ...
        100*acc1, sum(pred1 == T.Cause), nInc, 100*acc2, sum(pred2 == T.Cause), nInc);

allCats = union(unique(T.CauseShort), unique(shortCause(pred2)));
trueC = categorical(T.CauseShort, allCats);
predC = categorical(shortCause(pred2), allCats);
fig = figure("Color","w","Position",[100 100 900 700]);
if exist("confusionchart", "file")
    cc = confusionchart(fig, trueC, predC);
    cc.Title = sprintf("Keyword classifier v2 vs IOGP CAUSE (accuracy %.0f%%)", 100*acc2);
    cc.RowSummary = "row-normalized";
else
    heatmap(fig, table(trueC, predC), "predC", "trueC");
    title(sprintf("Keyword classifier v2 vs IOGP CAUSE (accuracy %.0f%%)", 100*acc2));
end
saveFig(fig, outDir, "07_confusion_keyword_classifier");

% Narratives the rules get wrong, and why
wrong1 = find(pred1 ~= T.Cause);
W = table(wrong1, T.CauseShort(wrong1), shortCause(pred1(wrong1)), shortCause(pred2(wrong1)), ...
    'VariableNames', {'Incident','IOGP_Cause','Predicted_v1','Predicted_v2'});
disp(W);
writetable(W, fullfile(outDir, "keyword_misclassified.csv"));
say(['FIG 7: Most errors come from words with two meanings: "line of fire" is safety jargon, ' ...
         '"ignition key" is a vehicle part and "overboard line" is a pipe, yet all three triggered ' ...
         'the fire or drowning rules. Some errors are not the rules'' fault: two road-vehicle ' ...
         'collisions are coded "Struck by" in one record and "Caught in" in another, so no keyword ' ...
         'rule can match both.\n']);

%% 6. People (ACTS) vs Process (CONDITIONS) attribution
% Every causal factor entry is counted as listed (a factor that appears
% twice in one record counts twice). Each incident is labelled:
%   People-dominant  : at least 2/3 of its entries are PEOPLE (ACTS)
%   Process-dominant : at most 1/3 of its entries are PEOPLE (ACTS)
%   Mixed            : anything in between
%   Not allocated    : "No Causal Factors Allocated" in the report

attrCats = ["People-dominant","Mixed","Process-dominant","Not allocated"];
T.Attribution = categorical(attributionLabel(T.nPeople, T.nProcess), attrCats);
T.Pending = contains(T.Actions, ["pending","under investigation"], "IgnoreCase", true);

summaryAttr = groupsummary(T, "Attribution", "sum", "Deaths");
disp(summaryAttr);
fprintf("Causal factor entries: %d PEOPLE (ACTS) vs %d PROCESS (CONDITIONS)\n", sum(T.nPeople), sum(T.nProcess));
fprintf("%d incidents have no causal factors allocated; %d have corrective actions pending investigation.\n", ...
        sum(T.Attribution == "Not allocated"), sum(T.Pending));

% Split by cause and by activity
fig = figure("Color","w","Position",[100 100 900 900]);
colororder(fig, [0.85 0.33 0.10; 0.93 0.69 0.13; 0.00 0.45 0.74; 0.6 0.6 0.6]);
tl = tiledlayout(fig, 2, 1, "TileSpacing","compact");
nexttile(tl);
[cats, C] = crossCount(T.CauseShort, T.Attribution, attrCats);
barh(categorical(cats, cats), C, "stacked"); xlabel("Incidents"); title("Attribution by cause"); grid on;
nexttile(tl);
[cats, C] = crossCount(T.ActivityShort, T.Attribution, attrCats);
barh(categorical(cats, cats), C, "stacked"); xlabel("Incidents"); title("Attribution by activity"); grid on;
lg = legend(attrCats); lg.Layout.Tile = "south"; lg.Orientation = "horizontal";
showSaved(fig, outDir, "08_attribution_by_cause_activity");   % Live Editor squeezes this chart, so show the saved PNG

% Most frequent factor on each side
sides = ["People","Process"];
fig = figure("Color","w","Position",[100 100 900 800]);
tl = tiledlayout(fig, 2, 1, "TileSpacing","compact");
for s = 1:2
    Fs = F(F.Side == sides(s), :);
    gc = sortrows(groupcounts(Fs, "Factor"), "GroupCount", "descend");
    gc = gc(1:min(6, height(gc)), :);
    gc = flipud(gc);
    labels = extractAfter(gc.Factor, ": ");              % drop the category prefix
    labels(ismissing(labels)) = gc.Factor(ismissing(labels));
    tooLong = strlength(labels) > 45;
    labels(tooLong) = extractBefore(labels(tooLong), 43) + "...";
    labels = matlab.lang.makeUniqueStrings(labels);
    nexttile(tl);
    barh(categorical(labels, labels), gc.GroupCount);
    xlabel("Entries"); grid on;
    title(sprintf("Top %s factors", upper(sides(s))));
    fprintf("Most frequent %s factor: %s (%d entries)\n", upper(sides(s)), gc.Factor(end), gc.GroupCount(end));
end
showSaved(fig, outDir, "09_top_causal_factors");   % Live Editor squeezes this chart, so show the saved PNG
say(['FIG 8-9: Most incidents are Mixed, and the two most common factors mirror each other: ' ...
         'the worker was "in the line of fire" (PEOPLE) because the hazard was not identified in the ' ...
         'risk assessment (PROCESS). The same event is recorded on both sides of the ledger.\n']);

%% 7. How confident can we be?
% * 40 incidents from one year is a small sample: a single multi-fatality
%   event moves the percentages a lot.
% * The People/Process split depends on how each company's investigators
%   code factors; there is no common standard for how many factors to list.
% * 3 incidents have no factors and 3 are still under investigation.
% * The 2/3 and 1/3 thresholds are a choice; changing them moves incidents
%   between Mixed and the dominant classes.
% To be confident we would need several years of reports (2015-2025),
% a check of the threshold sensitivity, and ideally the same incidents
% independently re-coded by a second analyst to measure agreement.

%% 8. Export
writetable(T, fullfile(outDir, "iogp_2025_fatal_incidents.csv"));
writetable(F, fullfile(outDir, "iogp_2025_causal_factors.csv"));
fprintf("\nSaved tables and figures to ""%s""\n", outDir);

%% 9. Advanced track: does the remedy match the diagnosis?
% The CORRECTIVE ACTIONS field is free text with no coding. Each action is split
% into single statements and placed on the NIOSH hierarchy of controls, from
% strongest to weakest: Elimination > Substitution > Engineering >
% Administrative > PPE. A statement naming several controls is credited with
% the strongest one named (PPE is checked before Administrative so that
% "ensure harnesses are worn" counts as PPE). Statements that name no control
% (e.g. "Pending investigation") are left unclassified.
%
% Question: do incidents attributed mainly to PEOPLE (ACTS) receive weaker,
% administrative remedies than incidents attributed to PROCESS (CONDITIONS)?

tierNames = ["Elimination","Substitution","Engineering","PPE","Administrative"];
A = actionStatements(T);                         % one row per statement
A.Tier = categorical(controlTier(A.Statement), [tierNames "Unclassified"]);
A.Attribution = T.Attribution(A.IncidentID);
A.Hard = ismember(string(A.Tier), ["Elimination","Substitution","Engineering"]);
cls = A(A.Tier ~= "Unclassified", :);
writetable(A, fullfile(outDir, "corrective_actions_hierarchy.csv"));

nStat = height(A); nCls = height(cls);
fprintf("\n%d action statements, %d classified onto the hierarchy of controls\n", nStat, nCls);
disp(groupcounts(cls, "Tier"));

% Share of each control tier by attribution class
attrUsed = ["People-dominant","Mixed","Process-dominant"];
P = zeros(numel(attrUsed), numel(tierNames));
for i = 1:numel(attrUsed)
    sub = cls(cls.Attribution == attrUsed(i), :);
    for j = 1:numel(tierNames)
        P(i,j) = 100 * mean(sub.Tier == tierNames(j));
    end
end
fig = figure("Color","w","Position",[100 100 900 420]);
colororder(fig, [0.10 0.45 0.20; 0.40 0.70 0.30; 0.00 0.45 0.74; 0.85 0.33 0.10; 0.75 0.75 0.75]);
barh(categorical(attrUsed, attrUsed), P, "stacked");
xlabel("% of corrective-action statements"); xlim([0 100]); grid on;
legend(tierNames, "Location","southoutside", "Orientation","horizontal");
title("Corrective actions on the hierarchy of controls, by attribution");
saveFig(fig, outDir, "10_remedy_hierarchy_by_attribution");
say("FIG 10: %.0f%% of all corrective actions are administrative (procedures, training, " + ...
    "supervision) and %.0f%% are engineering controls; %d are elimination or substitution, " + ...
    "the two strongest tiers.", 100*mean(cls.Tier == "Administrative"), ...
    100*mean(cls.Tier == "Engineering"), sum(ismember(string(cls.Tier), ["Elimination","Substitution"])));

% Incident level: share of "hard" controls (elimination, substitution, engineering)
[g, ids] = findgroups(cls.IncidentID);
hardShare = splitapply(@mean, double(cls.Hard), g);
incAttr = T.Attribution(ids);
people  = hardShare(incAttr == "People-dominant");
process = hardShare(incAttr == "Process-dominant");
mixed   = hardShare(incAttr == "Mixed");

% Effect size: rank-biserial correlation (Mann-Whitney), permutation p-value
[rb, pPerm] = rankBiserial(process, people, 20000);
fprintf("Mean share of hard controls: People-dominant %.0f%% (n=%d), Mixed %.0f%% (n=%d), " + ...
        "Process-dominant %.0f%% (n=%d)\n", 100*mean(people), numel(people), 100*mean(mixed), ...
        numel(mixed), 100*mean(process), numel(process));
fprintf("Rank-biserial effect size (Process vs People) = %.2f, permutation p = %.2f\n", rb, pPerm);

fig = figure("Color","w","Position",[100 100 800 420]);
grp = [repmat("People-dominant", numel(people), 1); repmat("Mixed", numel(mixed), 1); ...
       repmat("Process-dominant", numel(process), 1)];
swarmchart(categorical(grp, attrUsed), 100*[people; mixed; process], 60, "filled", "MarkerFaceAlpha", 0.7);
hold on;
plot(categorical(attrUsed, attrUsed), 100*[mean(people) mean(mixed) mean(process)], "k_", "MarkerSize", 40, "LineWidth", 2);
ylabel("% of an incident's actions that are hard controls"); ylim([-5 105]); grid on;
title(sprintf("Hard (engineering or better) controls per incident · effect size r = %.2f, p = %.2f", rb, pPerm));
saveFig(fig, outDir, "11_hard_controls_per_incident");
say("FIG 11: Incidents blamed mainly on people received the fewest hard controls " + ...
    "(mean %.0f%%, and %d of %d got none at all) versus %.0f%% for process-dominant incidents. " + ...
    "The direction supports the hypothesis, but the effect is small (r = %.2f) and not " + ...
    "statistically significant (p = %.2f) with only %d and %d incidents.", ...
    100*mean(people), sum(people == 0), numel(people), 100*mean(process), rb, pPerm, ...
    numel(people), numel(process));

% Limits of this analysis
% * Keyword rules place statements on the hierarchy; corrective_actions_hierarchy.csv
%   lists every statement and its tier so the coding can be audited by hand.
% * Some statements are lessons rather than actions ("supervisory lapses lead
%   to unsafe work practices"); they are coded by the control they point to.
% * Actions within one incident are not independent, so the test is done per
%   incident, which leaves a small sample. More years of reports are needed.

%% ===================== Local functions =====================

function [T, F] = parseIOGPReport(txt)
% Parse an IOGP fatal incident report into an incident table T and a
% causal factor table F (one row per factor entry).
    txt = char(txt);
    txt = strrep(txt, char(13), '');
    % PDFs often use special hyphen/dash characters; turn them into '-'
    txt = regexprep(txt, ['[' char([8208 8209 8210 8211 8212 8722]) ']'], '-');
    k = strfind(txt, 'For the full analysis');          % drop back cover
    if ~isempty(k); txt = txt(1:k(1)-1); end
    txt = regexprep(txt, 'Safety performance indicators.{1,5}\d{4} data: Fatal incident reports', '');
    txt = regexprep(txt, '^[ \t]*\d+[ \t]*$', '', 'lineanchors');   % page numbers
    txt = strrep(txt, 'No fatal incidents reported.', '');

    regPat = ['(AFRICA|ASIA/AUSTRALASIA|EUROPE|MIDDLE EAST|NORTH AMERICA|' ...
              'RUSSIA & CENTRAL ASIA|SOUTH & CENTRAL AMERICA)\s+(ONSHORE|OFFSHORE)'];
    [hStart, hTok] = regexp(txt, regPat, 'start', 'tokens');
    dStart = regexp(txt, '(?<![A-Z])DATE:', 'start');
    n = numel(dStart);

    S = struct([]);
    fID = []; fSide = strings(0,1); fFactor = strings(0,1);
    for i = 1:n
        s = dStart(i);
        if i < n; e = dStart(i+1) - 1; else; e = numel(txt); end
        h = find(hStart < s, 1, 'last');
        rec = regexprep(txt(s:e), regPat, '');

        S(i).ID       = i;
        S(i).Date     = datetime(getField(rec, 'DATE:\s*(.*?)\s*(?=COUNTRY:)'), ...
                                 'InputFormat', 'dd MMM yyyy', 'Locale', 'en_US');
        if isempty(h)
            S(i).Region = "Unknown"; S(i).Location = "Unknown";
        else
            S(i).Region   = titleCase(hTok{h}{1});
            S(i).Location = titleCase(hTok{h}{2});
        end
        S(i).Country  = getField(rec, 'COUNTRY:\s*(.*?)\s*(?=NUMBER OF DEATHS:)');
        S(i).Deaths   = str2double(getField(rec, 'NUMBER OF DEATHS:\s*(\d+)'));
        S(i).Function = getField(rec, 'FUNCTION:\s*(.*?)\s*(?=CAUSE:)');
        S(i).Cause    = getField(rec, 'CAUSE:\s*(.*?)\s*(?=ACTIVITY:)');
        S(i).Activity = getField(rec, 'ACTIVITY:\s*(.*?)\s*(?=PRIMARY LIFE\W{0,2}SAVING RULE:)');
        S(i).PrimaryRule = getField(rec, ['PRIMARY LIFE\W{0,2}SAVING RULE:\s*(.*?)\s*' ...
            '(?=SECON\w*ARY LIFE\W{0,2}SAVING RULE:|FATALITY|PERMANENT IMPAIRMENT|NARRATIVE:)']);
        S(i).Narrative = getField(rec, 'NARRATIVE:\s*(.*?)\s*(?=WHAT WENT WRONG:)');
        S(i).WhatWentWrong = getField(rec, 'WHAT WENT WRONG:\s*(.*?)\s*(?=CORRECTIVE ACTIONS AND RECOMMENDATIONS:)');
        S(i).Actions  = getField(rec, 'CORRECTIVE ACTIONS AND RECOMMENDATIONS:\s*(.*?)\s*(?=CAUSAL FACTORS:)');
        causal        = getField(rec, 'CAUSAL FACTORS:\s*(.*)');

        ftok = regexp(char(causal), ['(PEOPLE \(ACTS\)|PROCESS \(CONDITIONS\)):\s*(.*?)\s*' ...
                      '(?=PEOPLE \(ACTS\):|PROCESS \(CONDITIONS\):|$)'], 'tokens');
        side = strings(numel(ftok), 1); fac = strings(numel(ftok), 1);
        for j = 1:numel(ftok)
            if startsWith(ftok{j}{1}, 'PEOPLE'); side(j) = "People"; else; side(j) = "Process"; end
            fac(j) = string(strtrim(ftok{j}{2}));
        end
        S(i).nPeople  = sum(side == "People");
        S(i).nProcess = sum(side == "Process");
        fID = [fID; repmat(i, numel(ftok), 1)]; %#ok<AGROW>
        fSide = [fSide; side];                  %#ok<AGROW>
        fFactor = [fFactor; fac];               %#ok<AGROW>
    end
    T = struct2table(S);
    fCategory = extractBefore(fFactor + ":", ":");
    F = table(fID, fSide, fCategory, fFactor, ...
        'VariableNames', {'IncidentID','Side','Category','Factor'});
end

function v = getField(rec, pat)
    tok = regexp(rec, pat, 'tokens', 'once');
    if isempty(tok)
        v = "";
    else
        v = string(strtrim(regexprep(tok{1}, '\s+', ' ')));
    end
end

function s = titleCase(x)
    s = string(regexprep(lower(x), '(^|[\s/])(\w)', '$1${upper($2)}'));
end

function docs = preprocessNarratives(textData, extraStopWords)
    textData = regexprep(lower(textData), '\d+', ' ');
    docs = tokenizedDocument(textData);
    docs = addPartOfSpeechDetails(docs);
    docs = removeStopWords(docs);
    docs = normalizeWords(docs, 'Style', 'lemma');
    docs = erasePunctuation(docs);
    docs = removeShortWords(docs, 2);
    docs = removeLongWords(docs, 15);
    docs = removeWords(docs, extraStopWords);
end

function rules = keywordRules()
% {IOGP cause, regular expression}, checked in this order
    rules = {
        "Aviation accident",        "helicopter|aircraft|airplane|aviation"
        "Assault or violent act",   "ambush|armed|gunm|shot dead|shooting|assault"
        "Exposure electrical",      "electrocut|electric shock|live electrical|live line|\<kv\>|energi[sz]ed"
        "Water related, drowning",  "drown|overboard|over board|into the sea|into the water|water pit"
        "Explosion, fire or burns", "explosion|explod|fire|burn|flash|ignit"
        "Exposure noise, chemical, biological, vibration, extreme temperature", ...
                                    "\<bees?\>|chemical|h2s|toxic|heat stroke|asphyx|fumes"
        "Falls from height",        "fell from|fall from|fell through|fell to the ground|from height|at height|monkey board"
        "Dropped objects",          "dropped|falling|fell on|fell onto|released"
        "Caught in, under or between (excl. dropped objects)", ...
                                    "caught|in between|pinned|crush|trapped|underneath|rolled over"
        "Struck by (not dropped object)", "struck|\<hit\>|collision|impact|vehicle|truck"
        };
end

function pred = keywordClassify(textData, rules, removeFalseFriends)
    textData = lower(textData);
    if removeFalseFriends
        % phrases that look like a cause keyword but are not
        textData = erase(textData, ["line of fire", "ignition key", "overboard line"]);
    end
    pred = repmat("Unspecified - Other", numel(textData), 1);
    for i = 1:numel(textData)
        for r = 1:size(rules, 1)
            if ~isempty(regexp(textData(i), rules{r,2}, 'once'))
                pred(i) = rules{r,1};
                break;
            end
        end
    end
end

function lab = attributionLabel(nPeople, nProcess)
    total = nPeople + nProcess;
    share = nPeople ./ max(total, 1);
    lab = repmat("Mixed", numel(total), 1);
    lab(share >= 2/3) = "People-dominant";
    lab(share <= 1/3) = "Process-dominant";
    lab(total == 0)   = "Not allocated";
end

function [cats, C] = crossCount(groupVar, stackVar, stackCats)
    cats = unique(groupVar);
    C = zeros(numel(cats), numel(stackCats));
    for i = 1:numel(cats)
        for j = 1:numel(stackCats)
            C(i,j) = sum(groupVar == cats(i) & stackVar == stackCats(j));
        end
    end
    [~, order] = sort(sum(C, 2), 'ascend');
    cats = cats(order); C = C(order, :);
end

function s = shortCause(c)
    c = string(c);
    long  = ["Caught in, under or between (excl. dropped objects)", "Explosion, fire or burns", ...
             "Exposure noise, chemical, biological, vibration, extreme temperature", ...
             "Struck by (not dropped object)", "Water related, drowning", "Unspecified - Other", ...
             "Exposure electrical", "Assault or violent act", "Aviation accident", "Falls from height"];
    short = ["Caught in/between", "Explosion/fire", "Exposure (chem/bio/heat)", "Struck by", ...
             "Drowning", "Unspecified", "Electrical", "Assault", "Aviation", "Fall from height"];
    s = c;
    for k = 1:numel(long); s(c == long(k)) = short(k); end
end

function s = shortActivity(a)
    a = string(a);
    long  = ["Construction, commissioning, decommissioning", "Drilling, workover, well operations", ...
             "Lifting, crane, rigging, deck operations", "Maintenance, inspection, testing", ...
             "Production operations", "Unspecified - other"];
    short = ["Construction", "Drilling/well ops", "Lifting/crane", "Maintenance", "Production", "Unspecified"];
    s = a;
    for k = 1:numel(long); s(a == long(k)) = short(k); end
end

function [lat, lon] = countryCoords(country)
% Approximate country centroids (degrees)
    names = ["Nigeria","Angola","Cameroon","India","Indonesia","Pakistan","Malaysia","South Korea", ...
             "UK","Kuwait","UAE","Mexico","USA","Kazakhstan","Azerbaijan","Argentina","Peru", ...
             "Norway","Brazil","Egypt","Iraq","Oman","Saudi Arabia","Qatar","China","Australia", ...
             "Canada","Algeria","Libya","Russia","Netherlands","Thailand","Vietnam","Brunei", ...
             "Colombia","Venezuela","Trinidad and Tobago","Ghana","Congo","Gabon","Bahrain","Iran", ...
             "Turkmenistan","Uzbekistan","Ecuador","Bolivia","Italy","Denmark","Germany","Myanmar"];
    ll = [9.08 8.68; -11.20 17.87; 7.37 12.35; 20.59 78.96; -0.79 113.92; 30.38 69.35; 4.21 101.98; ...
          35.91 127.77; 55.38 -3.44; 29.31 47.48; 23.42 53.85; 23.63 -102.55; 37.09 -95.71; ...
          48.02 66.92; 40.14 47.58; -38.42 -63.62; -9.19 -75.02; 60.47 8.47; -14.24 -51.93; ...
          26.82 30.80; 33.22 43.68; 21.51 55.92; 23.89 45.08; 25.35 51.18; 35.86 104.20; ...
          -25.27 133.78; 56.13 -106.35; 28.03 1.66; 26.34 17.23; 61.52 105.32; 52.13 5.29; ...
          15.87 100.99; 14.06 108.28; 4.54 114.73; 4.57 -74.30; 6.42 -66.59; 10.69 -61.22; ...
          7.95 -1.02; -0.23 15.83; -0.80 11.61; 26.07 50.56; 32.43 53.69; 38.97 59.56; ...
          41.38 64.59; -1.83 -78.18; -16.29 -63.59; 41.87 12.57; 56.26 9.50; 51.17 10.45; 21.91 95.96];
    lat = nan(numel(country), 1); lon = nan(numel(country), 1);
    for i = 1:numel(country)
        k = find(names == string(country(i)), 1);
        if ~isempty(k); lat(i) = ll(k,1); lon(i) = ll(k,2); end
    end
end

function A = actionStatements(T)
% Split each incident's corrective actions into single statements.
    ids = []; st = strings(0, 1);
    for i = 1:height(T)
        t = regexprep(char(T.Actions(i)), '\s+', ' ');
        t = strrep(t, char(8226), '|');                          % bullet points
        t = regexprep(t, '(^|\s)\d{1,2}\.\s+(?=[A-Z])', '$1|');  % numbered lists
        parts = regexp(t, '\||(?<=[.;])\s+(?=[A-Z])', 'split');
        parts = regexprep(string(parts), '^[\s.;]+|[\s.;]+$', '');
        parts = parts(strlength(parts) > 15);
        ids = [ids; repmat(T.ID(i), numel(parts), 1)];            %#ok<AGROW>
        st = [st; parts(:)];                                     %#ok<AGROW>
    end
    A = table(ids, st, 'VariableNames', {'IncidentID', 'Statement'});
end

function tier = controlTier(statements)
% Strongest control named in each statement (NIOSH hierarchy of controls).
    rules = {
        "Elimination",    'eliminat|remove the need|no longer (be )?(required|used|performed|permitted)|discontinu|avoid the need|do away with'
        "Substitution",   'substitut|replac\w* (\w+ ){0,3}with|switch(ed)? to|remotely operated|remote(ly)? (operat|control)|alternative (method|equipment|tool)'
        "Engineering",    'install|guard|interlock|barrier|barricad|fenc|redesign|design|modif|engineer|retrofit|upgrad|sensor|alarm|camera|automat|cage|anchor point|grating|locking|mechanical|physical|isolat|relief valve|shield|lighting|handrail|non.?slip'
        "PPE",            '\<ppe\>|personal protective|harness|helmet|hard hat|gloves|life ?jacket|life vest|goggles|respirator|\<fpd\>|fall protection device|safety glasses|lanyard'
        "Administrative", 'procedure|training|train|awareness|permit|supervis|communicat|toolbox|brief|competen|audit|polic|risk assessment|\<jsa\>|\<jha\>|inspect|enforc|reinforc|lesson|standard|verif|adher|complian|ensure|culture|monitor|plan|review|sign|instruct|rule|zone|oversight|report|assess|check|manag|intervention|discipline|stop work|coach|mentor'
        };
    s = lower(statements);
    tier = repmat("Unclassified", numel(s), 1);
    for i = 1:numel(s)
        for r = 1:size(rules, 1)
            if ~isempty(regexp(s(i), rules{r, 2}, 'once'))
                tier(i) = rules{r, 1};
                break;
            end
        end
    end
end

function [r, p] = rankBiserial(x, y, nPerm)
% Rank-biserial correlation r = P(x > y) - P(x < y), with a permutation test
% on the difference in means (two-sided). Base MATLAB only.
    x = x(:); y = y(:);
    gt = sum(x > y', 'all'); lt = sum(x < y', 'all');
    r = (gt - lt) / (numel(x) * numel(y));
    obs = abs(mean(x) - mean(y));
    pooled = [x; y]; nx = numel(x);
    s = RandStream('mt19937ar', 'Seed', 1);
    hits = 0;
    for k = 1:nPerm
        z = pooled(randperm(s, numel(pooled)));
        hits = hits + (abs(mean(z(1:nx)) - mean(z(nx+1:end))) >= obs - 1e-12);
    end
    p = hits / nPerm;
end

function say(fmt, varargin)
% Print a takeaway sentence, wrapped so it fits on the exported page
    s = strtrim(sprintf(fmt, varargin{:}));
    s = regexprep(s, '(.{1,85})(\s+|$)', '$1\n');
    fprintf('\n%s', s);
end

function showSaved(fig, outDir, name)
% Save the chart at full size, then display the saved image instead of the
% live figure (the Live Editor shrinks figures with long axis labels)
    saveFig(fig, outDir, name);
    close(fig);
    img = imread(fullfile(outDir, name + ".png"));
    f = figure("Color", "w", "Position", [100 100 size(img,2)/1.5 size(img,1)/1.5]);
    ax = axes(f, "Position", [0 0 1 1]);
    image(ax, img);
    axis(ax, "image", "off");
end

function saveFig(fig, outDir, name)
    exportgraphics(fig, fullfile(outDir, name + ".png"), "Resolution", 150);
end

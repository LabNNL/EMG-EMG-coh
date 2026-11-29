% CC4B_FIGURE_ALONG_CYCLE  Figure from cc4's saved profiles (read-only): the
% coherence at every instant of the gait cycle per age group, above the share
% of legs where both muscles are in a burst, with the POI split into its
% co-active part (grey: common active window) and the rest (light grey).
%
% Reads   Results/crosstalk_controls/cc4_active_only_auc/CC4_PROFILES.mat (run cc4 first)
% Writes  Results/crosstalk_controls/cc4_active_only_auc/CC4_COHERENCE_AND_COACTIVATION_ALONG_CYCLE.png

here = fileparts(mfilename('fullpath')); root = fullfile(here, '..', '..');
run(fullfile(root,'startup.m')); addpath(fullfile(root,'Tools','validity_checks'));
C = config_emg('coherence_metric', "poi");   % checks of the whole-POI results
St = vc_style();
L = load(fullfile(root,'Results','checks','crosstalk_controls','cc4_active_only_auc','CC4_PROFILES.mat'));
R = L.R; A = L.A; P1 = L.P1; P2 = L.P2; tp = L.tp;
ages = ["JeunesEnfants","Enfants","Adolescents","Adultes"]; agesFR = ["Jeunes enfants","Enfants","Adolescents","Adultes"];
pairs = ["TAprox_TAdist","SOL_GM"]; bands = ["HighBeta","Gamma"];
f = figure('Visible','off','Color','w','Position',[50 50 1400 900]);
tl = tiledlayout(f, 4, 2, 'TileSpacing','compact','Padding','compact');
for ip = 1:2
  for ib = 1:2
    sel0 = R.band==bands(ib) & R.pair_name==pairs(ip);
    Wp = C.physio.phase_windows_pct.(pairs(ip));
    if Wp.start_pct <= Wp.end_pct, poi = tp>=Wp.start_pct & tp<=Wp.end_pct; else, poi = tp>=Wp.start_pct | tp<=Wp.end_pct; end
    coact = mean(P1(sel0,:)>=0.5 & P2(sel0,:)>=0.5, 1);
    % --- coherence panel
    ax = nexttile(tl, (ip-1)*4 + ib); hold(ax,'on');
    yl = [0.08 0.30];
    shade(ax, tp, poi & coact>=0.5, yl, St.window);   % POI and co-active (common window)
    shade(ax, tp, poi & coact<0.5, yl, St.window_rest);    % POI but not co-active
    hh = gobjects(1,4);
    for ia = 1:4
      s = sel0 & R.age_group==ages(ia);
      hh(ia) = plot(ax, tp, mean(A(s,:),1,'omitnan'), '-', 'Color', St.age_cols(ia,:), 'LineWidth', 1.6);
    end
    yline(ax, 0.1, ':', '1/N', 'Color', St.ink);
    xlim(ax,[0 100]); ylim(ax,yl); ax.YGrid='on'; ax.GridColor=St.grid; set(ax,'XColor',St.ink,'YColor',St.ink,'XTickLabel',[]);
    title(ax, sprintf('%s %s : cohérence le long du cycle', strrep(pairs(ip),'_','–'), bands(ib)), 'FontWeight','normal','Color',St.ink);
    ylabel(ax, 'AUC_{norm} instantanée');
    if ip==1 && ib==1, legend(hh, agesFR, 'Location','northoutside','Orientation','horizontal','Box','off'); end
    % --- activity panel
    ax = nexttile(tl, (ip-1)*4 + 2 + ib); hold(ax,'on');
    shade(ax, tp, poi & coact>=0.5, [0 1], St.window);
    shade(ax, tp, poi & coact<0.5, [0 1], St.window_rest);
    for ia = 1:4
      s = sel0 & R.age_group==ages(ia);
      plot(ax, tp, mean(P1(s,:)>=0.5 & P2(s,:)>=0.5,1), '-', 'Color', St.age_cols(ia,:), 'LineWidth', 1.2);
    end
    yline(ax, 0.5, ':', 'Color', St.ink);
    xlim(ax,[0 100]); ylim(ax,[0 1]); ax.YGrid='on'; ax.GridColor=St.grid; set(ax,'XColor',St.ink,'YColor',St.ink);
    ylabel(ax, 'Part des jambes co-actives'); xlabel(ax, '% du cycle de marche (0 = contact du talon)');
  end
end
% The grey window is the COMMON window of the along-cycle SPM only; the AUC
% metric uses each signal's own co-active instants (lower panels: share of
% signals whose metric includes each instant).
annotation(f,'textbox',[0.50 0.955 0.50 0.045],'String',{'Gris : fenêtre commune (POI où ≥ 50 % des jambes sont co-actives), utilisée seulement pour le SPM le long du cycle ; gris clair : reste du POI.', 'La métrique AUC utilise les instants co-actifs propres à chaque signal (panneaux du bas : part des signaux qui incluent chaque instant).'},'EdgeColor','none','HorizontalAlignment','center','Color',St.ink,'FontSize',9);
exportgraphics(f, fullfile(root,'Results','checks','crosstalk_controls','cc4_active_only_auc','CC4_COHERENCE_AND_COACTIVATION_ALONG_CYCLE.png'), 'Resolution', 140);
close(f);
function shade(ax, tp, m, yl, col)
  d = diff([false, m, false]); st = find(d==1); en = find(d==-1)-1;
  for k = 1:numel(st), patch(ax, tp([st(k) en(k) en(k) st(k)]), yl([1 1 2 2]), col, 'EdgeColor','none','HandleVisibility','off'); end
end

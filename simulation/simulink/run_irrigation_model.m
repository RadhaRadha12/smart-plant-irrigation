%% Run irrigation_model.slx, check results, save plots and a model picture (added Dec 2026)
here = fileparts(mfilename('fullpath'));  cd(here);  addpath(fullfile(here, '..'));
mdl = 'irrigation_model';
if ~exist(fullfile(here, [mdl '.slx']), 'file'), build_irrigation_model; end
irrigation_params;
load_system(mdl);
out = sim(mdl);
outDir = fullfile(here, 'results');  if ~exist(outDir, 'dir'), mkdir(outDir); end
gs = @(n) deal(out.(n).Time, squeeze(out.(n).Data));
[ts, sm] = gs('sm');  [~, smt] = gs('sm_t');  [tv, vs] = gs('valve');  [~, vt] = gs('valve_t');
[~, wS] = gs('water');  [~, wT] = gs('water_t');  [~, Ah] = gs('Ah');
st = @(x, tt) sum(x(1:end-1) .* diff(tt));       % hours for which a 0/1 signal was true
fprintf('\n--- Simulink irrigation model (7 days) ---\n');
fprintf('                       Sensor control   Daily timer\n');
fprintf('Water used (L)        : %8.2f        %8.2f\n', wS(end), wT(end));
fprintf('Hours water-stressed  : %8.1f        %8.1f\n', st(sm < soil.stress, ts), st(smt < soil.stress, ts));
fprintf('Hours waterlogged     : %8.1f        %8.1f\n', st(sm > soil.fc, ts), st(smt > soil.fc, ts));
fprintf('Valve openings        : %8d\n', sum(diff([0; vs > 0]) == 1));
fprintf('Battery: %.2f Ah used in the week -> about %.1f days on a %.1f Ah pack\n', Ah(end), bat.Ah/(Ah(end)/7), bat.Ah);

f = figure('Color','w','Position',[100 100 950 600]);  try, theme(f,'light'); catch, end
tiledlayout(f, 2, 1, 'TileSpacing','compact');
nexttile; plot(ts/24, 100*sm, 'b', 'LineWidth', 1.3); hold on;
plot(ts/24, 100*smt, 'Color', [0.85 0.33 0.1], 'LineWidth', 1.1);
yline(ctrl.on_pct, 'b:', 'Valve ON'); yline(ctrl.off_pct, 'b:', 'Valve OFF');
yline(100*soil.stress, 'r--', 'Plant stress'); yline(100*soil.fc, 'k--', 'Field capacity');
ylabel('Soil moisture (%)'); legend('Sensor control', 'Daily timer', 'Location','southwest'); grid on;
title('Simulink model: soil moisture, sensor control vs daily timer');
nexttile; stairs(tv/24, vs, 'b', 'LineWidth', 1.1); hold on;
stairs(tv/24, 1.6 + vt, 'Color', [0.85 0.33 0.1], 'LineWidth', 1.1);
yticks([0 1 1.6 2.6]); yticklabels({'off','on','off','on'}); ylim([-0.2 2.9]);
xlabel('Time (days)'); ylabel('Valve'); legend('Sensor control', 'Daily timer'); grid on;
exportgraphics(f, fullfile(outDir, 'irrigation_simulink_results.png'), 'Resolution', 150);
print(['-s' mdl], '-dpng', '-r150', fullfile(outDir, 'irrigation_simulink_model.png'));

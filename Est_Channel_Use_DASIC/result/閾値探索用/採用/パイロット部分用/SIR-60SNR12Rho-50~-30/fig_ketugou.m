clear; close all; clc;

% ==========================================
% 1. 設定パネル (パイロット部比較用)
% ==========================================
base_names = [
    "Type2(2stage)DASIC1", ...
    "Type2(2stage)DASIC2"
];

% 凡例ラベル (必要に応じて変更してください)
legend_strs = {
    'Pilot: 1-stage DASIC', ...
    'Pilot: 2-stage DASIC'
};

% 色の指定 (1段: 青, 2段: 赤)
colors = {'b', 'r'};

% マーカーの指定 (1段: 'o', 2段: 's')
markers = {'o', 's'};

% 保存するファイル名
out_filename = 'Threshold_Pilot.eps';

% ==========================================
% 2. .figファイルからのデータ抽出
% ==========================================
xData = cell(1, length(base_names));
yData = cell(1, length(base_names));

for f = 1:length(base_names)
    filename = base_names(f) + ".fig";
    if exist(filename, 'file')
        fig_tmp = openfig(filename, 'invisible');
        ax = gca(fig_tmp);
        lines = findobj(ax, 'Type', 'line');
        
        x_tmp = get(lines(1), 'XData');
        y_tmp = get(lines(1), 'YData');
        
        % X軸の昇順にソート
        [x_sorted, idx] = unique(x_tmp(:).');
        y_sorted = y_tmp(idx);
        
        xData{f} = x_sorted;
        yData{f} = y_sorted;
        
        close(fig_tmp);
    else
        warning('%s が見つかりません。', filename);
    end
end

% ==========================================
% 3. プロット処理 (semilogy版)
% ==========================================
figure('Position', [1, 71, 813, 725]);
set(gca, 'YScale', 'log'); % ← hold on の前（または後の set(gca,...) 内）で必須
hold on;

l = gobjects(1, length(base_names));
for f = 1:length(base_names)
    if ~isempty(xData{f})
        x_plot = 10 * log10(xData{f}); % リニア値 -> dB変換
        y_plot = yData{f};
        y_plot(y_plot == 0) = NaN;     % log(0) を防ぐ
        
        l(f) = semilogy(x_plot, y_plot, ...
            'Color', colors{f}, ...
            'Marker', markers{f}, ...
            'LineStyle', '-', ...
            'LineWidth', 2, ...
            'MarkerSize', 15, ...
            'MarkerFaceColor', 'w');
    end
end

% --- グラフの装飾と凡例設定 ---
grid on;
box on;
axis([-15 5 1e-5 1e-2]);
set(gca, 'LineWidth', 2, 'FontSize', 29, 'FontName', 'Times New Roman', ...
    'YScale', 'log', 'XTick', -15:5:5, 'YTick', 10.^(-5:1:-2), 'Layer', 'top');
axis square;
hold off;
set(gca, 'XTick', -15:5:5, 'YTick', [1e-5 1e-4 1e-3 1e-2]);

xlabel('Residual ISR $\tilde{\zeta}_{\mathrm{A}}$ [dB]', ...
    'FontName', 'Times New Roman', 'Interpreter', 'latex', 'FontSize', 30);
ylabel('BER', ...
    'FontName', 'Times New Roman', 'FontSize', 30);

lgd = legend(l, legend_strs, ...
    'FontSize', 22, 'FontName', 'Times New Roman', 'Interpreter', 'latex');
lgd.NumColumns = 1;
lgd.Location = 'northwest'; % グラフの形状に合わせて 'southeast' 等に変更可


clear; close all; clc;

% ==========================================
% 1. 設定パネル
% ==========================================
base_names = [
    "Type1(1stage)", ...
    "Type1(2stage)", ...
    "Type2(1stage)", ...
    "Type2(2stage)"
];

legend_strs = {
    'Type 1 (1-stage)', ...
    'Type 1 (2-stage)', ...
    'Type 2 (1-stage)', ...
    'Type 2 (2-stage)'
};

% 色の指定
colors_type1 = {'b', 'r'};
colors_type2 = {'c', '#D95319'};
colors = [colors_type1, colors_type2];

% マーカーの指定 (1段: 'o', 2段: 's')
markers = {'o', 's', 'o', 's'};

% 保存するファイル名
out_filename = 'Threshold.eps';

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
% 3. プロット処理
% ==========================================
figure('Position', [1, 71, 813, 725]);
hold on;

l = gobjects(1, length(base_names));
for f = 1:length(base_names)
    if ~isempty(xData{f})
        x_plot = 10 * log10(xData{f}); % リニア値 -> dB変換
        y_plot = yData{f};
        y_plot(y_plot == 0) = NaN;
        
        % ※縦軸を対数表示にしたい場合は plot を semilogy に変更
        l(f) = plot(x_plot, y_plot, ...
            'Color', colors{f}, ...
            'Marker', markers{f}, ...
            'LineStyle', '-', ...
            'LineWidth', 2, ...
            'MarkerSize', 15, ...
            'MarkerFaceColor', 'w');
    end
end

% --- グラフの装飾と凡例設定 (fig_ketugou_2.m 準拠) ---
grid on;
box on;
axis([10 14 0.1 0.25]);
set(gca, 'LineWidth', 2, 'FontSize', 29, 'FontName', 'Times New Roman', ...
    'XTick', 10:0.5:14, 'YTick', [0.1, 0.2, 0.25], 'Layer', 'top');

xlabel('Residual ISR $\tilde{\zeta}_{\mathrm{A}}$ [dB]', ...
    'FontName', 'Times New Roman', 'Interpreter', 'latex', 'FontSize', 30);
ylabel('BER', ...
    'FontName', 'Times New Roman', 'FontSize', 30);

lgd = legend(l, legend_strs, ...
    'FontSize', 22, 'FontName', 'Times New Roman', 'Interpreter', 'latex');
lgd.NumColumns = 1;
lgd.Location = 'northwest'; % 右肩上がりグラフのため左上に配置

% 凡例位置を微調整したい場合は以下を有効化
% drawnow;
% lgd.Position(1) = lgd.Position(1) + 0.02;
% lgd.Position(2) = lgd.Position(2) - 0.02;

axis square;
hold off;

% EPS出力用 (必要に応じてコメントアウト解除)
% exportgraphics(gcf, out_filename, 'ContentType', 'vector');
clear; close all; clc;

% ==========================================
% 1. 設定パネル
% ==========================================
% 指定されたSIRのパターン (3種類)
sir_values = [-10, -30, -50];

% 手法ごとのファイル名のプレフィックス
methods = {'WoXbEst', '1Est', '2Est', '2Adap'};

% 凡例表示用の手法名 (SNR-BERと統一)
method_names = {'Naive CSI', 'Type 2 (1-stage)', 'Type 2 (2-stage)', 'Type 2 (Adaptive)'};

% 色とマーカーの設定 (SNR-BERと完全統一)
colors = {'#77AC30', 'c', '#D95319', '#D946EF'};
% SNR-BER: -10(o), -20(s), -30(^), -40(v), -50(d) -> -10, -30, -50 を抽出
markers = {'o', '^', 'd'};

% 保存するファイル名
out_filename = 'WindowSize_BER.eps';

% ==========================================
% 2. .figファイルからのデータ抽出
% ==========================================
dataX = cell(length(methods), length(sir_values));
dataY = cell(length(methods), length(sir_values));

for m = 1:length(methods)
    for s = 1:length(sir_values)
        filename = sprintf('%sSir%d.fig', methods{m}, sir_values(s));
        if exist(filename, 'file')
            fig = openfig(filename, 'invisible');
            ax = gca(fig);
            lines = findobj(ax, 'Type', 'line');
            for i = 1:length(lines)
                dataX{m, s} = get(lines(i), 'XData');
                dataY{m, s} = get(lines(i), 'YData');
            end
            close(fig);
        else
            fprintf('警告: %s が見つかりません。\n', filename);
        end
    end
end

% ==========================================
% 3. プロット処理
% ==========================================
figure('Position', [1, 71, 813, 725]);
set(gca, 'YScale', 'log');
hold on;

% メインデータのプロット
for m = 1:length(methods)
    for s = 1:length(sir_values)
        if ~isempty(dataX{m,s})
            x_plot = dataX{m,s};
            y_plot = dataY{m,s};
            
            % BERが0の値をNaNに置き換えて対数グラフの破綻を防ぐ
            y_plot(y_plot == 0) = NaN;
            
            semilogy(x_plot, y_plot, ...
                'Color', colors{m}, 'Marker', markers{s}, ...
                'LineStyle', '-', 'LineWidth', 2, ...
                'MarkerSize', 15, 'MarkerFaceColor', 'w'); % 白塗りつぶし
        end
    end
end

% ==========================================
% 4. グラフの装飾と凡例設定
% ==========================================
grid on;
box on; % 四辺を2ptの枠線で囲む

% X軸の範囲は窓幅の最大値に合わせて調整
axis([0 16 10^-5 1]);

set(gca, 'LineWidth', 2, 'FontSize', 29, 'FontName', 'Times New Roman', ...
    'YScale', 'log', 'XTick', 0:2:16, 'YTick', 10.^(-5:1:0), 'Layer', 'top');

xlabel('Window size $W_\mathrm{AA}$', 'FontName', 'Times New Roman', 'Interpreter', 'latex', 'FontSize', 30);
ylabel('BER', 'FontName', 'Times New Roman', 'FontSize', 30);

% --- 凡例（Legend）の作成 ---
h_legend_items = [];
legend_strs = {};

% 手法の凡例（線の色で区別）
for m = 1:length(methods)
    h_dummy = plot(NaN, NaN, '-', 'Color', colors{m}, 'LineWidth', 2);
    h_legend_items = [h_legend_items, h_dummy];
    legend_strs{end+1} = method_names{m};
end

% ※SIRのマーカー凡例をグラフ内に出したい場合は以下をコメント解除してください
% for s = 1:length(sir_values)
%     h_dummy = plot(NaN, NaN, 'k', 'Marker', markers{s}, ...
%         'LineStyle', 'none', 'MarkerSize', 15, ...
%         'MarkerFaceColor', 'w', 'LineWidth', 1.5);
%     h_legend_items = [h_legend_items, h_dummy];
%     legend_strs{end+1} = sprintf('$\\eta=%d$ dB', sir_values(s));
% end

lgd = legend(h_legend_items, legend_strs, 'FontSize', 22, 'FontName', 'Times New Roman', 'Interpreter', 'latex');
lgd.NumColumns = 1;
lgd.Location = 'northwest'; % プロットと被る場合は 'southeast' や 'northeast' 等に変更してください

axis square;
hold off;

% exportgraphics(gcf, out_filename, 'ContentType', 'vector');
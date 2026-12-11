%% CSI・Nullサブキャリア・適応切り替えDASIC (Pilot / Data) 対応 窓幅-BERメインスクリプト
clear;
clc;
startTime = clock;

% ==========================================
% 1. シミュレーション基本パラメータ
% ==========================================
SIM.SNR         = 10;               % 固定SNR [dB]
SIM.WinWid_list = [1 2 4 8 16];     % SI(AA)窓幅のリスト
SIM.SIR         = -30;              % 希望信号対干渉電力比 [dB]
SIM.rho         = -3;               % SI遅延波電力比 [dB]
SIM.Nrho        = -3;               % 3波目以降の減衰比 [dB]

SIM.w_loop      = 5;
SIM.nsamp       = 3 * 10^SIM.w_loop; % 最大試行パケット数
SIM.err_max     = 300;               % 打ち切りエラーパケット数

% ==========================================
% 2. システム・チャネルパラメータ
% ==========================================
SIM.nsym    = 64;               % サブキャリア数 K
SIM.ndata   = SIM.nsym;
SIM.over    = 2;                % オーバーサンプリング係数 gamma
SIM.delayA  = 1;                % SI遅延サンプル数 tau (overと同じで1シンボル遅延)
SIM.delayB  = 2;                % 所望信号遅延サンプル数
SIM.int     = 1;                % インタリーバ (1:あり, 2:なし)
SIM.AA      = 2;                % AA間パス数
SIM.AB      = 16;               % AB間パス数
SIM.null    = 'true';           % Nullサブキャリア ('true' or 'false')
SIM.LLRclip = 1e10;

G.Q         = 4;                % 変調次数 (QPSK)
G.ml        = log2(G.Q);

% ==========================================
% 3. 動作モード・チャネル推定設定
% ==========================================
SIM.CSI        = 'false';       % 所望CSI推定 ('true':推定あり, 'false':完全CSI)
SIM.PilotSym   = 'LTF';         % パイロット系列 ('QPSK' or 'LTF')
SIM.PilotMode  = 'simul';       % パイロット送信方式 ('alter' or 'simul')

% パイロット部モード: 'Perfect', 'WoSIC', 'SIC', 'DASIC1', 'DASIC2', 'Adap'
SIM.modeAB     = 'Adap';

% データ部モード: 'Perfect', 'est', 'xb_est', 'DASIC1', 'DASIC2', 'xb_est1', 'xb_est2', 'Type1Adap', 'Type2Adap'
SIM.mode       = 'Type2Adap';
SIM.detmode    = 'BCJR';        % 検出方式

% 窓幅・推定方式 ('MMSE', 'DFT', 'IFFT', 'MDFT', 'BMDFT', 'Wo')
SIM.ABWinWid   = 16;            % 所望チャネル推定の窓幅
SIM.WindModeAA = 'MMSE';
SIM.WindModeAB = 'MMSE';

% ==========================================
% 4. 適応切り替え閾値設定 [dB]
% ==========================================
SIM.RefSNR_dB             = 12;   % 閾値を決定した基準SNR [dB]

% パイロット部閾値 (基準SNRにおける残留SI閾値)
SIM.PilotThresh_dB        = -3.0;

% データ部閾値 (基準SNRにおける残留SI閾値)
SIM.Thresh_Type1_NoCSI_dB = 12;   % Type 1・完全CSI
SIM.Thresh_Type2_NoCSI_dB = 10;   % Type 2・完全CSI
SIM.Thresh_Type1_CSI_dB   = 15;   % Type 1・CSI推定あり
SIM.Thresh_Type2_CSI_dB   = 11;   % Type 2・CSI推定あり

% ==========================================
% 5. タスク分割処理 (並列計算の効率化)
% ==========================================
num_split = 5; % 1つの窓幅あたり5分割

SIM.nsamp   = ceil(SIM.nsamp / num_split);
SIM.err_max = ceil(SIM.err_max / num_split);

% 窓幅リストを複製
Win_list = repmat(SIM.WinWid_list, 1, num_split);

% 結果格納用配列
noe_raw      = zeros(size(Win_list));
nod_raw      = zeros(size(Win_list));
nod_p_raw    = zeros(size(Win_list)); % 総パケット数
pilot_s2_raw = zeros(size(Win_list)); % パイロット部2段目選択回数
data_s2_raw  = zeros(size(Win_list)); % データ部2段目選択回数

% ==========================================
% 6. 並列シミュレーション実行
% ==========================================
parfor idx = 1:length(Win_list)
    RES = main_task_nullsub_DASIC_window(Win_list(idx), idx, SIM, G);
    
    noe_raw(idx)      = RES.noe;
    nod_raw(idx)      = RES.nod;
    nod_p_raw(idx)    = RES.nod_p;
    pilot_s2_raw(idx) = RES.pilot_stage2_cnt;
    data_s2_raw(idx)  = RES.data_stage2_cnt;
end

elapsedTime = etime(clock, startTime);
fprintf('Elapsed time is %2.1f seconds\n', elapsedTime);

% ==========================================
% 7. 結果の集計とログ出力
% ==========================================
BER            = zeros(size(SIM.WinWid_list));
pilot_s2_ratio = zeros(size(SIM.WinWid_list));
data_s2_ratio  = zeros(size(SIM.WinWid_list));

fprintf('\n=== Window-BER Summary (Mode: %s | ModeAB: %s | CSI: %s | SNR: %d dB | SIR: %d dB) ===\n', ...
    SIM.mode, SIM.modeAB, SIM.CSI, SIM.SNR, SIM.SIR);
fprintf('WinWid |      BER      | Pilot S2 Ratio (cnt/pkt)    | Data S2 Ratio (cnt/pkt)\n');
fprintf('---------------------------------------------------------------------------------\n');

for i = 1:length(SIM.WinWid_list)
    target_win = SIM.WinWid_list(i);
    idx_match  = (Win_list == target_win);
    
    total_noe = sum(noe_raw(idx_match));
    total_nod = sum(nod_raw(idx_match));
    total_pkt = sum(nod_p_raw(idx_match));
    p_s2_cnt  = sum(pilot_s2_raw(idx_match));
    d_s2_cnt  = sum(data_s2_raw(idx_match));
    
    BER(i)            = total_noe / total_nod;
    pilot_s2_ratio(i) = (p_s2_cnt / total_pkt) * 100;
    data_s2_ratio(i)  = (d_s2_cnt / total_pkt) * 100;
    
    fprintf(' %5d |  %.5e  | %6.2f%% (%7d/%7d) | %6.2f%% (%7d/%7d)\n', ...
        target_win, BER(i), pilot_s2_ratio(i), p_s2_cnt, total_pkt, ...
        data_s2_ratio(i), d_s2_cnt, total_pkt);
end

total_all_pkt = sum(nod_p_raw);
total_all_p2  = sum(pilot_s2_raw);
total_all_d2  = sum(data_s2_raw);
fprintf('---------------------------------------------------------------------------------\n');
fprintf('Overall Pilot Stage-2 Ratio: %6.2f%% (%d / %d)\n', (total_all_p2 / total_all_pkt) * 100, total_all_p2, total_all_pkt);
fprintf('Overall Data  Stage-2 Ratio: %6.2f%% (%d / %d)\n\n', (total_all_d2 / total_all_pkt) * 100, total_all_d2, total_all_pkt);

% ==========================================
% 8. BER特性図の作成
% ==========================================
plot_BER;
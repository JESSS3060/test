function [results, all_data] = main_joint_simulation()
% MAIN_JOINT_SIMULATION 主仿真控制模块
%
% 输出:
%   results - 仿真结果汇总
%   all_data - 完整仿真数据（用于后续分析）
%
% 功能:
%   1. 协调所有模块执行
%   2. 支持多接入方案对比
%   3. 生成结果报告和图表
%
% 使用方法:
%   [results, all_data] = main_joint_simulation();

    %% ==================== 系统信息 ====================
    fprintf('\n');
    fprintf('============================================================\n');
    fprintf('  卫星CDN订阅请求随机接入联合仿真框架\n');
    fprintf('  Satellite CDN Subscription Random Access Joint Simulation\n');
    fprintf('============================================================\n\n');
    
    tic;  % 开始计时
    
    %% ==================== 步骤1: 参数配置 ====================
    fprintf('【步骤 1/6】参数配置...\n');
    params = config_parameters();
    
    % 创建结果目录
    if ~exist(params.output.result_dir, 'dir')
        mkdir(params.output.result_dir);
    end
    
    %% ==================== 步骤2: 生成订阅场景 ====================
    fprintf('\n【步骤 2/6】生成订阅场景...\n');
    [subscription_scenario, cdn_state] = generate_subscription_scenario(params);
    
    %% ==================== 步骤3: 计算卫星可见性 ====================
    fprintf('\n【步骤 3/6】计算卫星可见性...\n');
    [visibility, sat_state] = calculate_satellite_visibility(params, subscription_scenario.node_assignments);
    
    %% ==================== 步骤4: 多接入方案仿真 ====================
    fprintf('\n【步骤 4/6】多接入方案仿真...\n');
    
    % 存储各方案结果
    access_case_names = {'Case 1: 纯ALOHA', 'Case 2: 调度接入', ...
                         'Case 3: 带重复调度', 'Case 4: 轮询调度'};
    
    access_results_all = cell(4, 1);
    subscription_status_all = cell(4, 1);
    cdn_results_all = cell(4, 1);
    comparison_all = cell(4, 1);
    
    for case_idx = 1:4
        fprintf('\n  ------ %s ------\n', access_case_names{case_idx});
        
        % 修改接入方案
        params.sim.access_case = case_idx;
        
        % 执行随机接入仿真
        [access_results_all{case_idx}, subscription_status_all{case_idx}] = ...
            simulate_random_access(params, subscription_scenario, visibility, sat_state);
        
        % 执行CDN性能评估
        [cdn_results_all{case_idx}, comparison_all{case_idx}] = ...
            evaluate_cdn_performance(params, subscription_scenario, cdn_state, ...
                                     access_results_all{case_idx}, subscription_status_all{case_idx});
    end
    
    %% ==================== 步骤5: 结果汇总与对比分析 ====================
    fprintf('\n【步骤 5/6】结果汇总与对比分析...\n');
    
    results = struct();
    
    % 接入性能对比
    results.access = struct();
    results.access.case_names = access_case_names;
   % 接入性能对比 - 使用循环提取
results.access.success_rate = zeros(1, 4);
results.access.PER = zeros(1, 4);
results.access.total_energy_J = zeros(1, 4);

for case_idx = 1:4
    results.access.success_rate(case_idx) = access_results_all{case_idx}.overall_success_rate;
    results.access.PER(case_idx) = access_results_all{case_idx}.overall_PER;
    results.access.total_energy_J(case_idx) = access_results_all{case_idx}.total_energy_J;
end
    
    % CDN性能对比
results.cdn.cache_hit_rate_ideal = cdn_results_all{1}.cache_hit_rate_ideal;
results.cdn.cache_hit_rate_actual = zeros(1, 4);
results.cdn.degradation_percent = zeros(1, 4);
results.cdn.cost_increase_percent = zeros(1, 4);

for case_idx = 1:4
    results.cdn.cache_hit_rate_actual(case_idx) = cdn_results_all{case_idx}.cache_hit_rate_actual;
    results.cdn.degradation_percent(case_idx) = comparison_all{case_idx}.cache_hit_rate.degradation;
    results.cdn.cost_increase_percent(case_idx) = comparison_all{case_idx}.cost.increase;
end
    
    % 有效节点对比
    results.nodes = struct();
    for case_idx = 1:4
        results.nodes.effective_nodes(:, case_idx) = access_results_all{case_idx}.group_effective_nodes;
    end
    
    %% ==================== 步骤6: 生成图表 ====================
    fprintf('\n【步骤 6/6】生成图表...\n');
    
    if params.output.plot_figures
        % 图1: 接入成功率对比
        figure('Name', '接入性能对比', 'Position', [100, 100, 1200, 400]);
        
        subplot(1, 3, 1);
        bar(results.access.success_rate * 100);
        set(gca, 'XTickLabel', {'Case1', 'Case2', 'Case3', 'Case4'});
        ylabel('成功率 (%)');
        title('订阅请求成功率');
        grid on;
        
        subplot(1, 3, 2);
        bar(results.access.PER * 100);
        set(gca, 'XTickLabel', {'Case1', 'Case2', 'Case3', 'Case4'});
        ylabel('PER (%)');
        title('误包率');
        grid on;
        
        subplot(1, 3, 3);
        bar(results.access.total_energy_J);
        set(gca, 'XTickLabel', {'Case1', 'Case2', 'Case3', 'Case4'});
        ylabel('能耗 (J)');
        title('总能耗');
        grid on;
        
        % 图2: CDN性能对比
        figure('Name', 'CDN性能对比', 'Position', [100, 100, 1200, 400]);
        
        subplot(1, 3, 1);
       ideal_line = results.cdn.cache_hit_rate_ideal * ones(1, 4);
actual_values = results.cdn.cache_hit_rate_actual;
bar_data = [ideal_line; actual_values] * 100;
bar(bar_data');
        hold on;
        yline(results.cdn.cache_hit_rate_ideal * 100, 'r--', '理想值');
        set(gca, 'XTickLabel', {'Case1', 'Case2', 'Case3', 'Case4'});
        ylabel('缓存命中率 (%)');
        title('缓存命中率对比');
        legend('实际值', '理想值');
        grid on;
        
        subplot(1, 3, 2);
        bar(results.cdn.degradation_percent);
        set(gca, 'XTickLabel', {'Case1', 'Case2', 'Case3', 'Case4'});
        ylabel('性能下降 (%)');
        title('接入质量导致的性能下降');
        grid on;
        
        subplot(1, 3, 3);
        bar(results.cdn.cost_increase_percent);
        set(gca, 'XTickLabel', {'Case1', 'Case2', 'Case3', 'Case4'});
        ylabel('成本增加 (%)');
        title('接入质量导致的成本增加');
        grid on;
        
        % 图3: 缓存容量扫描曲线
        figure('Name', '缓存容量扫描', 'Position', [100, 100, 800, 500]);
        
        colors = {'b', 'r', 'g', 'm'};
        hold on;
        for case_idx = 1:4
            plot(cdn_results_all{case_idx}.cache_capacity_range, ...
                 cdn_results_all{case_idx}.cache_hit_curve_actual * 100, ...
                 ['-', colors{case_idx}], 'LineWidth', 2);
        end
        plot(cdn_results_all{1}.cache_capacity_range, ...
             cdn_results_all{1}.cache_hit_curve_ideal * 100, ...
             'k--', 'LineWidth', 2);
        
        xlabel('缓存容量');
        ylabel('缓存命中率 (%)');
        title('缓存容量 vs 缓存命中率');
        legend([access_case_names, {'理想情况'}], 'Location', 'Southeast');
        grid on;
        
        % 图4: 各组有效节点数
        figure('Name', '各组有效节点', 'Position', [100, 100, 600, 400]);
        
        bar(results.nodes.effective_nodes);
        xlabel('多播组');
        ylabel('有效节点数');
        title('各多播组有效订阅节点数');
        legend(access_case_names, 'Location', 'Best');
        grid on;
    end
    
    %% ==================== 保存结果 ====================
    if params.output.save_results
        % 构建完整数据结构
        all_data = struct();
        all_data.params = params;
        all_data.subscription_scenario = subscription_scenario;
        all_data.cdn_state = cdn_state;
        all_data.visibility = visibility;
        all_data.sat_state = sat_state;
        all_data.access_results_all = access_results_all;
        all_data.subscription_status_all = subscription_status_all;
        all_data.cdn_results_all = cdn_results_all;
        all_data.comparison_all = comparison_all;
        
        % 保存到文件
        timestamp_str = datestr(now, 'yyyymmdd_HHMMSS');
        save(fullfile(params.output.result_dir, ['joint_simulation_', timestamp_str, '.mat']), ...
             'results', 'all_data', '-v7.3');
        
        fprintf('\n结果已保存至: %s\n', fullfile(params.output.result_dir, ['joint_simulation_', timestamp_str, '.mat']));
    end
    
    %% ==================== 打印汇总报告 ====================
    elapsed_time = toc;
    
    fprintf('\n');
    fprintf('============================================================\n');
    fprintf('                    仿真结果汇总报告                         \n');
    fprintf('============================================================\n\n');
    
    fprintf('【仿真配置】\n');
    fprintf('  总节点数: %d\n', params.subscribe.N_nodes);
    fprintf('  波束数: %d\n', params.mcast.N_beams);
    fprintf('  多播组数: %d\n', params.mcast.N_groups);
    fprintf('  卫星数: %d\n', params.sat.N_satellites);
    fprintf('  仿真时长: %.1f 秒\n', params.subscribe.window_duration);
    fprintf('\n');
    
    fprintf('【接入性能对比】\n');
    fprintf('  %-20s  %10s  %10s  %12s\n', '方案', '成功率', 'PER', '能耗(J)');
    fprintf('  %-20s  %10s  %10s  %12s\n', '----', '------', '---', '-------');
    for case_idx = 1:4
        fprintf('  %-20s  %9.1f%%  %9.1f%%  %12.2f\n', ...
                access_case_names{case_idx}, ...
                results.access.success_rate(case_idx) * 100, ...
                results.access.PER(case_idx) * 100, ...
                results.access.total_energy_J(case_idx));
    end
    fprintf('\n');
    
    fprintf('【CDN性能对比】\n');
    fprintf('  理想缓存命中率: %.2f%%\n', results.cdn.cache_hit_rate_ideal * 100);
    fprintf('  %-20s  %12s  %12s  %12s\n', '方案', '实际命中率', '性能下降', '成本增加');
    fprintf('  %-20s  %12s  %12s  %12s\n', '----', '----------', '--------', '--------');
    for case_idx = 1:4
        fprintf('  %-20s  %11.2f%%  %11.2f%%  %11.2f%%\n', ...
                access_case_names{case_idx}, ...
                results.cdn.cache_hit_rate_actual(case_idx) * 100, ...
                results.cdn.degradation_percent(case_idx), ...
                results.cdn.cost_increase_percent(case_idx));
    end
    fprintf('\n');
    
    fprintf('【关键发现】\n');
    [~, best_case] = max(results.access.success_rate);
    fprintf('  最佳接入方案: %s (成功率 %.1f%%)\n', ...
            access_case_names{best_case}, results.access.success_rate(best_case) * 100);
    
    max_degradation = max(results.cdn.degradation_percent);
    fprintf('  最大性能下降: %.2f%% (Case %d)\n', max_degradation, ...
            find(results.cdn.degradation_percent == max_degradation));
    
    fprintf('  接入质量对CDN的平均影响: 性能下降 %.2f%%, 成本增加 %.2f%%\n', ...
            mean(results.cdn.degradation_percent), mean(results.cdn.cost_increase_percent));
    fprintf('\n');
    
    fprintf('【仿真耗时】%.2f 秒\n', elapsed_time);
    fprintf('============================================================\n\n');
    
end

function [cdn_results, comparison] = evaluate_cdn_performance(params, subscription_scenario, cdn_state, access_results, subscription_status)
% EVALUATE_CDN_PERFORMANCE CDN性能评估（修正版）
%
% 修正内容:
%   1. 改进缓存策略：所有节点缓存相同热门内容
%   2. 订阅成功率直接影响缓存命中率
%   3. 更合理的实际命中率模型

    %% ==================== 初始化 ====================
    if params.output.verbose
        fprintf('=== CDN性能评估 ===\n');
    end
    
    rng(params.sim.random_seed);
    
    %% ==================== 参数提取 ====================
    tot_contents = params.cdn.tot_contents;
    cache_capacity = params.cdn.cache_capacity;
    N_groups = params.mcast.N_groups;
    
    all_requests = cdn_state.all_requests;
    sorted_indices = cdn_state.sorted_indices;
    total_requests = length(all_requests);
    
    %% ==================== 缓存策略（修正）====================
    % 策略：所有节点缓存前cache_capacity个最热门内容
    % 这是最优策略，与原CDN论文一致
    
    cache_contents = sorted_indices(1:cache_capacity);  % 缓存的热门内容ID
    
    %% ==================== 理想缓存命中率 ====================
    % 理想情况：所有节点都能成功接收多播推送
    % 缓存命中 = 请求的内容在缓存中
    
    is_cached = ismember(all_requests, cache_contents);
    cache_hits_ideal = sum(is_cached);
    cache_hit_rate_ideal = cache_hits_ideal / total_requests;
    
    %% ==================== 实际缓存命中率（修正模型）====================
    % 核心改进：订阅成功率直接影响缓存命中率
    
    % 方案1：线性衰减模型
    % 实际命中率 = 理想命中率 × 订阅成功率
    overall_success_rate = access_results.overall_success_rate;
    
    cache_hit_rate_linear = cache_hit_rate_ideal * overall_success_rate;
    
    % 方案2：考虑部分命中（更实际的模型）
    % - 订阅成功的节点：100%从缓存获取
    % - 订阅失败的节点：仍可通过地面网络pull获取，但有延迟
    % 
    % 实际模型：成功的订阅能立即获得内容，失败的通过fallback机制
    % 这里我们用更合理的衰减模型
    
    % 衰减因子：考虑订阅失败后的补救措施
    fallback_factor = 0.3;  % 30%的失败请求仍能通过其他方式命中
    cache_hit_rate_actual = cache_hit_rate_ideal * (overall_success_rate + (1 - overall_success_rate) * fallback_factor);
    
    %% ==================== 按组详细分析 ====================
    group_success_rate = access_results.group_success_rate;
    group_effective_nodes = access_results.group_effective_nodes;
    
    % 每个组的缓存命中情况
    group_cache_hits = zeros(N_groups, 1);
    group_total_requests = zeros(N_groups, 1);
    
    for g = 1:N_groups
        % 该组对应的节点
        group_nodes = find(subscription_scenario.node_assignments.group_id == g);
        
        % 该组成功订阅的节点
        successful_nodes = sum(subscription_status.success(group_nodes));
        
        % 每组缓存内容（基于流行度分配）
        contents_per_group = floor(cache_capacity / N_groups);
        group_start = (g-1) * contents_per_group + 1;
        group_end = min(g * contents_per_group, cache_capacity);
        group_cached = cache_contents(group_start:group_end);
        
        % 该组请求命中情况
        group_requests_hit = sum(ismember(all_requests, group_cached));
        group_cache_hits(g) = group_requests_hit * group_success_rate(g);
        group_total_requests(g) = length(all_requests) / N_groups;  % 简化假设
    end
    
    %% ==================== 缓存容量扫描 ====================
    cache_capacity_range = 5:5:tot_contents;
    cache_hit_curve_ideal = zeros(length(cache_capacity_range), 1);
    cache_hit_curve_actual = zeros(length(cache_capacity_range), 1);
    
    for idx = 1:length(cache_capacity_range)
        cap = cache_capacity_range(idx);
        
        % 理想命中率
        cached = sorted_indices(1:cap);
        cache_hit_curve_ideal(idx) = sum(ismember(all_requests, cached)) / total_requests;
        
        % 实际命中率（考虑订阅成功率）
        cache_hit_curve_actual(idx) = cache_hit_curve_ideal(idx) * ...
            (overall_success_rate + (1 - overall_success_rate) * fallback_factor);
    end
    
    %% ==================== 带宽和成本计算 ====================
    GB_per_content = params.cdn.GB_per_content;
    N_beams = params.mcast.N_beams;
    
    % 流量计算（TB）
    % 地面网络：cache-miss的请求需要从源站获取
    terrestrial_traffic_ideal = (1 - cache_hit_rate_ideal) * total_requests * GB_per_content / 1e6;
    terrestrial_traffic_actual = (1 - cache_hit_rate_actual) * total_requests * GB_per_content / 1e6;
    
    % 卫星网络：推送内容到缓存节点
    % 理想：广播一次
    satellite_traffic_ideal = cache_capacity * GB_per_content / 1e6;
    % 实际：多播到各波束 × 成功订阅比例
    satellite_traffic_actual = cache_capacity * GB_per_content * N_beams * overall_success_rate / 1e6;
    
    % 成本计算
    terr_cost = params.cdn.terr_cost;
    sat_cost = params.cdn.sat_cost;
    
    total_cost_ideal = terrestrial_traffic_ideal * terr_cost + satellite_traffic_ideal * sat_cost;
    total_cost_actual = terrestrial_traffic_actual * terr_cost + satellite_traffic_actual * sat_cost;
    
    %% ==================== 对比分析 ====================
    comparison = struct();
    
    % 缓存命中率对比
    comparison.cache_hit_rate.ideal = cache_hit_rate_ideal;
    comparison.cache_hit_rate.actual = cache_hit_rate_actual;
    comparison.cache_hit_rate.linear = cache_hit_rate_linear;  % 线性模型结果
    
    if cache_hit_rate_ideal > 0
        comparison.cache_hit_rate.degradation = (cache_hit_rate_ideal - cache_hit_rate_actual) / cache_hit_rate_ideal * 100;
        comparison.cache_hit_rate.degradation_linear = (cache_hit_rate_ideal - cache_hit_rate_linear) / cache_hit_rate_ideal * 100;
    else
        comparison.cache_hit_rate.degradation = 0;
        comparison.cache_hit_rate.degradation_linear = 0;
    end
    
    % 流量对比
    comparison.traffic.terrestrial_ideal_TB = terrestrial_traffic_ideal;
    comparison.traffic.terrestrial_actual_TB = terrestrial_traffic_actual;
    comparison.traffic.satellite_ideal_TB = satellite_traffic_ideal;
    comparison.traffic.satellite_actual_TB = satellite_traffic_actual;
    
    % 成本对比
    comparison.cost.ideal = total_cost_ideal;
    comparison.cost.actual = total_cost_actual;
    if total_cost_ideal > 0
        comparison.cost.increase = (total_cost_actual - total_cost_ideal) / total_cost_ideal * 100;
    else
        comparison.cost.increase = 0;
    end
    
    % 接入质量影响
    comparison.access_impact.overall_success_rate = overall_success_rate;
    comparison.access_impact.fallback_factor = fallback_factor;
    
    %% ==================== 输出结果 ====================
    cdn_results = struct();
    cdn_results.cache_hit_rate_ideal = cache_hit_rate_ideal;
    cdn_results.cache_hit_rate_actual = cache_hit_rate_actual;
    cdn_results.cache_capacity_range = cache_capacity_range;
    cdn_results.cache_hit_curve_ideal = cache_hit_curve_ideal;
    cdn_results.cache_hit_curve_actual = cache_hit_curve_actual;
    cdn_results.terrestrial_traffic_TB = terrestrial_traffic_actual;
    cdn_results.satellite_traffic_TB = satellite_traffic_actual;
    cdn_results.total_cost = total_cost_actual;
    cdn_results.group_cache_hits = group_cache_hits;
    
    if params.output.verbose
        fprintf('  理想缓存命中率: %.2f%%\n', cache_hit_rate_ideal * 100);
        fprintf('  实际缓存命中率: %.2f%% (含fallback)\n', cache_hit_rate_actual * 100);
        fprintf('  线性模型命中率: %.2f%% (纯订阅率)\n', cache_hit_rate_linear * 100);
        fprintf('  性能下降: %.2f%%\n', comparison.cache_hit_rate.degradation);
        fprintf('  地面网络流量: %.2f TB (理想) vs %.2f TB (实际)\n', ...
            terrestrial_traffic_ideal, terrestrial_traffic_actual);
        fprintf('  卫星网络流量: %.2f TB (理想) vs %.2f TB (实际)\n', ...
            satellite_traffic_ideal, satellite_traffic_actual);
        fprintf('  总成本变化: +%.2f%%\n', comparison.cost.increase);
    end
end

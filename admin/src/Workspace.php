<?php
declare(strict_types=1);
namespace LocalLife;

use Throwable;

final class Workspace
{
    public static function filters(array $query): array
    {
        $result=[];
        foreach (['q','status','p'] as $key) {
            if (isset($query[$key]) && is_string($query[$key]) && $query[$key]!=='') { $result[$key]=$query[$key]; }
        }
        return $result;
    }

    public static function resource(SupabaseClient $api, string $page, array $query): array
    {
        if ($page === 'completions') {
            $data = $api->rpc('admin_list_booking_completions', [
                'p_search' => mb_substr((string)($query['q'] ?? ''), 0, 100),
                'p_status_filter' => (string)($query['status'] ?? ''),
                'p_page_number' => max(1, (int)($query['p'] ?? 1)),
            ]);

            $detail = null;
            if (!empty($query['id'])) {
                $targetId = Security::uuid((string)$query['id']);
                foreach (($data['items'] ?? []) as $item) {
                    if (($item['id'] ?? '') === $targetId) {
                        $detail = $item;
                        break;
                    }
                }
                if ($detail === null) {
                    $single = $api->rpc('admin_list_booking_completions', [
                        'p_search' => $targetId,
                        'p_status_filter' => '',
                        'p_page_number' => 1,
                    ]);
                    foreach (($single['items'] ?? []) as $item) {
                        if (($item['id'] ?? '') === $targetId) {
                            $detail = $item;
                            break;
                        }
                    }
                }
            }

            return [$data, $detail, []];
        }

        if ($page === 'payouts') {
            try {
                $data = $api->rpc('admin_list_provider_earnings', [
                    'p_search' => mb_substr((string)($query['q'] ?? ''), 0, 100),
                    'p_status_filter' => (string)($query['status'] ?? ''), 
                    'p_page_number' => max(1, (int)($query['p'] ?? 1))
                ]);
            } catch (Throwable $e) {
                $data = ['items' => [], 'total' => 0, 'page' => 1, 'page_size' => 20];
            }

            try {
                $cashouts = $api->request(
                    'GET', 
                    '/rest/v1/provider_withdrawals?select=*&order=created_at.desc&limit=50', 
                    [], 
                    $_SESSION['auth']['access_token']
                );
                $data['cashouts'] = is_array($cashouts) ? $cashouts : [];
                
                $providerIds = [];
                if (!empty($data['cashouts'])) {
                    $providerIds = array_merge($providerIds, array_column($data['cashouts'], 'provider_id'));
                }
                if (!empty($data['items'])) {
                    $providerIds = array_merge($providerIds, array_column($data['items'], 'provider_id'));
                }
                
                $providerIds = array_filter(array_unique($providerIds));
                
                if (!empty($providerIds)) {
                    $inQuery = implode(',', array_map(function($id) { return '"' . $id . '"'; }, $providerIds));
                    $profileMap = [];
                    
                    try {
                        $profiles = $api->request(
                            'GET', 
                            '/rest/v1/provider_profiles?select=provider_id,business_name&provider_id=in.(' . $inQuery . ')', 
                            [], 
                            $_SESSION['auth']['access_token']
                        );
                        
                        if (is_array($profiles)) {
                            foreach ($profiles as $p) {
                                $profileMap[$p['provider_id']] = $p['business_name'] ?: 'Unknown Provider';
                            }
                        }
                    } catch (Throwable $e) {
                    }

                    if (!empty($data['cashouts'])) {
                        foreach ($data['cashouts'] as &$c) {
                            if (isset($profileMap[$c['provider_id']])) {
                                $c['provider_name'] = $profileMap[$c['provider_id']];
                            }
                        }
                        unset($c);
                    }
                    
                    if (!empty($data['items'])) {
                        foreach ($data['items'] as &$item) {
                            if (isset($profileMap[$item['provider_id']])) {
                                $item['provider_name'] = $profileMap[$item['provider_id']];
                            }
                        }
                        unset($item);
                    }
                }
            } catch (Throwable $e) {
                $data['cashouts'] = [];
            }

            return [$data, null, []];
        }

        $data=$api->rpc('admin_list',['resource'=>$page,'search'=>mb_substr((string)($query['q'] ?? ''),0,100),'status_filter'=>(string)($query['status'] ?? ''),'page_number'=>max(1,(int)($query['p'] ?? 1))]);
        $detailResource=$page==='disputes' && ($query['source'] ?? '')==='provider' ? 'provider_support' : $page;
        $detailRpc=in_array($page,['disputes','bookings'],true)?'admin_operations_detail':'admin_detail';
        $detail=empty($query['id'])?null:$api->rpc($detailRpc,['resource'=>$detailResource,'record_id'=>Security::uuid((string)$query['id'])]);
        $choices=[];
        if ($page==='categories') {
            for ($i=1;$i<=100;$i++) {
                $chunk=$api->rpc('admin_list',['resource'=>'categories','page_number'=>$i]);
                $choices=array_merge($choices,$chunk['items']);
                if (count($choices)>=$chunk['total'] || !$chunk['items']) { break; }
            }
        }
        return [$data,$detail,$choices];
    }

    public static function recovery(array $post): array
    {
        $values=array_intersect_key($post,array_flip(['reason','status','name','description','color','parent_id','display_order','decision','subject','amount','active']));
        return ['action'=>$post['action'] ?? '', 'recordId'=>$post['record_id'] ?? '', 'values'=>array_filter($values,'is_string')];
    }
}
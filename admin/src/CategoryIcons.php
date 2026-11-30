<?php declare(strict_types=1);
namespace LocalLife;

final class CategoryIcons
{
    public const OPTIONS = [
        '' => 'None (no icon)',
        'Icons.build_outlined' => '🔧 General Repair & Maintenance',
        'Icons.ac_unit' => '❄️ Air-Conditioning & Cooling',
        'Icons.bolt' => '⚡ Electrical & Wiring',
        'Icons.water_drop_outlined' => '🚰 Plumbing & Water',
        'Icons.cleaning_services_outlined' => '🧹 Home Cleaning',
        'Icons.format_paint_outlined' => '🎨 Painting & Renovation',
        'Icons.local_shipping_outlined' => '🚚 Moving & Delivery',
        'Icons.grass' => '🌿 Gardening & Landscaping',
        'Icons.pest_control_outlined' => '🛡️ Pest Control & Security',
        'Icons.chat_bubble_outline' => '💬 General Consultation / Support',
        ];

    public const LEGACY = [
                'Icons.cleaning_services', 'Icons.plumbing', 'Icons.electrical_services',
                'Icons.ac_unit', 'Icons.handyman', 'Icons.format_paint',
                'Icons.carpenter', 'Icons.pest_control', 'Icons.grass',
                'Icons.local_shipping', 'Icons.security', 'Icons.home_repair_service',
                'Icons.kitchen', 'Icons.water_damage', 'Icons.roofing',
                'Icons.local_laundry_service', 'Icons.child_care', 'Icons.pets',
                'Icons.directions_car', 'Icons.computer', 'Icons.build',
                'Icons.miscellaneous_services',
            ];
}

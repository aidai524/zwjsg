<x-filament-widgets::widget>
    <x-filament::section heading="留存：每天新装的手机后来还在不在用" description="“—”是人还没有或者日子还没到；今天还没过完，算到今天的数会偏低">
        <table class="w-full text-sm">
            <thead>
                <tr class="text-left text-gray-500">
                    <th class="py-2">新装那天</th>
                    <th class="py-2">新装</th>
                    <th class="py-2">次日还在用</th>
                    <th class="py-2">七日还在用</th>
                </tr>
            </thead>
            <tbody>
                @foreach ($rows as $row)
                    <tr class="border-t border-gray-200 dark:border-white/10">
                        <td class="py-2">{{ $row['date'] }}</td>
                        <td class="py-2">{{ $row['new'] }}</td>
                        <td class="py-2">{{ $row['d1'] }}</td>
                        <td class="py-2">{{ $row['d7'] }}</td>
                    </tr>
                @endforeach
            </tbody>
        </table>
    </x-filament::section>
</x-filament-widgets::widget>

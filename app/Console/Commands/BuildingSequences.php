<?php

namespace App\Console\Commands;

use Illuminate\Console\Command;
use Illuminate\Database\Connection;
use Illuminate\Support\Facades\DB;
use Throwable;

class BuildingSequences extends Command
{
    protected $signature = 'building:sequences
        {action : install or run}
        {--database= : Laravel database connection}
        {--force : Allow changes in production}';

    protected $description = 'Install or run the PostgreSQL sequence repair function after a building import';

    public function handle(): int
    {
        $action = $this->argument('action');
        if (! in_array($action, ['install', 'run'], true)) {
            $this->error('Choose install or run.');
            return Command::FAILURE;
        }

        if ($this->laravel->environment('production') && ! $this->option('force')) {
            $this->error('Use --force in production. Pause imports and writers before running repairs.');
            return Command::FAILURE;
        }

        try {
            $db = DB::connection($this->option('database'));
            return $action === 'install' ? $this->installFunction($db) : $this->runFunction($db);
        } catch (Throwable $exception) {
            $this->error($exception->getMessage());
            return Command::FAILURE;
        }
    }

    private function installFunction(Connection $db): int
    {
        $db->unprepared(file_get_contents(database_path('sql/repair_building_sequences_function.sql')));
        $this->info('Installed building_info.repair_building_sequences() on '.$db->getDatabaseName());
        return Command::SUCCESS;
    }

    private function runFunction(Connection $db): int
    {
        $rows = $db->selectFromWriteConnection('SELECT * FROM building_info.repair_building_sequences()');
        $this->table(['Column or table', 'Sequence', 'Old next', 'Max ID', 'New next', 'Status'],
            array_map(static fn ($row) => (array) $row, $rows));
        return Command::SUCCESS;
    }
}

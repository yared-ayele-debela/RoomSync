<?php

namespace Tests\Feature\Api\V1;

use Tests\TestCase;

class HealthTest extends TestCase
{
    public function test_health_endpoint_returns_ok_json(): void
    {
        $response = $this->getJson('/api/v1/health');

        $response->assertOk()
            ->assertJsonStructure([
                'data' => [
                    'status',
                    'service',
                    'version',
                    'timestamp',
                ],
            ])
            ->assertJsonPath('data.status', 'ok')
            ->assertJsonPath('data.service', 'roomsync-api')
            ->assertJsonPath('data.version', 'v1');
    }

    public function test_unknown_api_route_returns_consistent_json_not_found(): void
    {
        $response = $this->getJson('/api/v1/does-not-exist');

        $response->assertNotFound()
            ->assertExactJson([
                'message' => 'Resource not found.',
                'code' => 'NOT_FOUND',
            ]);
    }
}

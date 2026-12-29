<?php

namespace Tests\Feature\Api\V1;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class AuthTest extends TestCase
{
    use RefreshDatabase;

    public function test_user_can_register_and_receive_token(): void
    {
        $response = $this->postJson('/api/v1/auth/register', [
            'name' => 'Alex Rivera',
            'email' => '  Alex@Example.COM ',
            'password' => 'StrongPass123!',
            'password_confirmation' => 'StrongPass123!',
            'device_name' => 'pixel-8',
        ]);

        $response->assertCreated()
            ->assertJsonStructure([
                'data' => [
                    'user' => ['id', 'name', 'email', 'created_at'],
                    'token',
                    'token_type',
                ],
            ])
            ->assertJsonPath('data.user.email', 'alex@example.com')
            ->assertJsonPath('data.token_type', 'Bearer')
            ->assertJsonMissingPath('data.user.password');

        $this->assertDatabaseHas('users', [
            'email' => 'alex@example.com',
            'name' => 'Alex Rivera',
        ]);
    }

    public function test_register_rejects_duplicate_email_case_insensitively(): void
    {
        User::factory()->create(['email' => 'alex@example.com']);

        $response = $this->postJson('/api/v1/auth/register', [
            'name' => 'Another Alex',
            'email' => 'ALEX@example.com',
            'password' => 'StrongPass123!',
            'password_confirmation' => 'StrongPass123!',
        ]);

        $response->assertUnprocessable()
            ->assertJsonPath('code', 'VALIDATION_ERROR')
            ->assertJsonValidationErrors(['email']);
    }

    public function test_user_can_login_fetch_me_and_logout(): void
    {
        User::factory()->create([
            'email' => 'sam@example.com',
            'password' => 'SecretPass123!',
        ]);

        $loginResponse = $this->postJson('/api/v1/auth/login', [
            'email' => 'SAM@example.com',
            'password' => 'SecretPass123!',
        ]);

        $loginResponse->assertOk();
        $token = (string) $loginResponse->json('data.token');
        $this->assertNotEmpty($token);

        $meResponse = $this->withToken($token)->getJson('/api/v1/auth/me');
        $meResponse->assertOk()
            ->assertJsonPath('data.user.email', 'sam@example.com')
            ->assertJsonPath('data.households', []);

        $logoutResponse = $this->withToken($token)->postJson('/api/v1/auth/logout');
        $logoutResponse->assertNoContent();

        $this->app['auth']->forgetGuards();

        $afterLogout = $this->withToken($token)->getJson('/api/v1/auth/me');
        $afterLogout->assertUnauthorized()
            ->assertJsonPath('code', 'UNAUTHENTICATED');
    }

    public function test_login_fails_with_invalid_credentials(): void
    {
        User::factory()->create([
            'email' => 'sam@example.com',
            'password' => 'SecretPass123!',
        ]);

        $response = $this->postJson('/api/v1/auth/login', [
            'email' => 'sam@example.com',
            'password' => 'WrongPassword!',
        ]);

        $response->assertUnprocessable()
            ->assertJsonPath('code', 'VALIDATION_ERROR')
            ->assertJsonValidationErrors(['email']);
    }

    public function test_unauthenticated_me_returns_401_json(): void
    {
        $response = $this->getJson('/api/v1/auth/me');

        $response->assertUnauthorized()
            ->assertExactJson([
                'message' => 'Unauthenticated.',
                'code' => 'UNAUTHENTICATED',
            ]);
    }
}

<?php

namespace Tests\Feature\Auth;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class ProfileAndPasswordTest extends TestCase
{
    use RefreshDatabase;

    public function test_authenticated_user_can_update_profile_name_and_email(): void
    {
        $user = User::factory()->create([
            'name' => 'Alice Rivera',
            'email' => 'alice@example.com',
        ]);

        Sanctum::actingAs($user);

        $response = $this->patchJson('/api/v1/auth/profile', [
            'name' => '  Alice M. Rivera  ',
            'email' => '  ALICE.NEW@Example.com ',
        ]);

        $response->assertOk()
            ->assertJsonPath('data.user.name', 'Alice M. Rivera')
            ->assertJsonPath('data.user.email', 'alice.new@example.com');

        $this->assertDatabaseHas('users', [
            'id' => $user->id,
            'name' => 'Alice M. Rivera',
            'email' => 'alice.new@example.com',
        ]);
    }

    public function test_profile_update_rejects_email_taken_by_another_user_but_allows_keeping_own_email(): void
    {
        $alice = User::factory()->create(['email' => 'alice@example.com']);
        User::factory()->create(['email' => 'bob@example.com']);

        Sanctum::actingAs($alice);

        $this->patchJson('/api/v1/auth/profile', [
            'name' => 'Alice Renamed',
            'email' => 'bob@example.com',
        ])->assertStatus(422)
            ->assertJsonValidationErrors(['email']);

        $this->patchJson('/api/v1/auth/profile', [
            'name' => 'Alice Renamed',
            'email' => 'alice@example.com',
        ])->assertOk()
            ->assertJsonPath('data.user.name', 'Alice Renamed');
    }

    public function test_authenticated_user_can_update_password_and_other_tokens_are_revoked(): void
    {
        $user = User::factory()->create([
            'email' => 'alice@example.com',
            'password' => 'OldPassword123!',
        ]);

        $otherToken = $user->createToken('old-device');
        $currentToken = $user->createToken('current-device');

        $response = $this->withToken($currentToken->plainTextToken)
            ->patchJson('/api/v1/auth/password', [
                'current_password' => 'OldPassword123!',
                'password' => 'NewPassword456!',
                'password_confirmation' => 'NewPassword456!',
            ]);

        $response->assertNoContent();

        $user->refresh();
        $this->assertTrue(Hash::check('NewPassword456!', $user->password));
        $this->assertDatabaseHas('personal_access_tokens', ['id' => $currentToken->accessToken->id]);
        $this->assertDatabaseMissing('personal_access_tokens', ['id' => $otherToken->accessToken->id]);
    }

    public function test_password_update_fails_when_current_password_is_wrong_or_unchanged(): void
    {
        $user = User::factory()->create([
            'password' => 'OldPassword123!',
        ]);

        Sanctum::actingAs($user);

        $this->patchJson('/api/v1/auth/password', [
            'current_password' => 'WrongPassword!',
            'password' => 'NewPassword456!',
            'password_confirmation' => 'NewPassword456!',
        ])->assertStatus(422)
            ->assertJsonValidationErrors(['current_password']);

        $this->patchJson('/api/v1/auth/password', [
            'current_password' => 'OldPassword123!',
            'password' => 'OldPassword123!',
            'password_confirmation' => 'OldPassword123!',
        ])->assertStatus(422)
            ->assertJsonValidationErrors(['password']);
    }

    public function test_unauthenticated_requests_to_profile_and_password_are_rejected(): void
    {
        $this->patchJson('/api/v1/auth/profile', [
            'name' => 'Anon',
            'email' => 'anon@example.com',
        ])->assertUnauthorized();

        $this->patchJson('/api/v1/auth/password', [
            'current_password' => 'OldPassword123!',
            'password' => 'NewPassword456!',
            'password_confirmation' => 'NewPassword456!',
        ])->assertUnauthorized();
    }
}

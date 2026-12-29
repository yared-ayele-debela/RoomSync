<?php

namespace Tests\Feature\Api\V1;

use App\Enums\HouseholdRole;
use App\Models\HouseholdInvitation;
use App\Models\HouseholdMember;
use App\Models\User;
use App\Services\HouseholdService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class HouseholdInvitationTest extends TestCase
{
    use RefreshDatabase;

    public function test_invitation_token_is_hashed_single_use_and_grants_membership(): void
    {
        $owner = User::factory()->create(['email' => 'owner@example.com']);
        $invitee = User::factory()->create(['email' => 'roommate@example.com']);

        $household = app(HouseholdService::class)->createHousehold($owner, 'Sunset Flat');

        Sanctum::actingAs($owner);

        $createResponse = $this->postJson("/api/v1/households/{$household->uuid}/invitations", [
            'email' => 'Roommate@Example.com',
            'role' => 'member',
        ]);

        $createResponse->assertCreated()
            ->assertJsonPath('data.invitation.email', 'roommate@example.com')
            ->assertJsonPath('data.invitation.status', 'pending')
            ->assertJsonMissingPath('data.invitation.token_hash');

        $plainToken = (string) $createResponse->json('data.token');
        $this->assertSame(64, strlen($plainToken));

        // Plaintext token must NOT be persisted; only SHA-256 hash is stored.
        $this->assertDatabaseHas('household_invitations', [
            'household_id' => $household->id,
            'email' => 'roommate@example.com',
            'token_hash' => hash('sha256', $plainToken),
        ]);
        $this->assertDatabaseMissing('household_invitations', [
            'token_hash' => $plainToken,
        ]);

        // Invitee accepts the invitation.
        Sanctum::actingAs($invitee);

        $acceptResponse = $this->postJson('/api/v1/invitations/accept', [
            'token' => $plainToken,
        ]);

        $acceptResponse->assertCreated()
            ->assertJsonPath('data.role', 'member')
            ->assertJsonPath('data.household.id', $household->uuid);

        $this->assertTrue($household->hasMember($invitee));

        // Replay of the same token must fail (single-use).
        $this->postJson('/api/v1/invitations/accept', [
            'token' => $plainToken,
        ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['token']);
    }

    public function test_invitation_enforces_email_match_expiry_and_revocation(): void
    {
        $owner = User::factory()->create(['email' => 'owner@example.com']);
        $targetUser = User::factory()->create(['email' => 'target@example.com']);
        $wrongUser = User::factory()->create(['email' => 'intruder@example.com']);

        $household = app(HouseholdService::class)->createHousehold($owner, 'Elm Loft');

        Sanctum::actingAs($owner);

        $createResponse = $this->postJson("/api/v1/households/{$household->uuid}/invitations", [
            'email' => 'target@example.com',
        ]);
        $token = (string) $createResponse->json('data.token');
        $invitationId = (string) $createResponse->json('data.invitation.id');

        // Different user cannot redeem target's token.
        Sanctum::actingAs($wrongUser);
        $this->postJson('/api/v1/invitations/accept', ['token' => $token])
            ->assertForbidden()
            ->assertJsonPath('code', 'FORBIDDEN');

        // Owner revokes invitation -> target can no longer accept.
        Sanctum::actingAs($owner);
        $this->deleteJson("/api/v1/households/{$household->uuid}/invitations/{$invitationId}")
            ->assertNoContent();

        Sanctum::actingAs($targetUser);
        $this->postJson('/api/v1/invitations/accept', ['token' => $token])
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['token']);

        // Create a new invitation and expire it -> cannot accept.
        Sanctum::actingAs($owner);
        $secondResponse = $this->postJson("/api/v1/households/{$household->uuid}/invitations", [
            'email' => 'target@example.com',
        ]);
        $secondToken = (string) $secondResponse->json('data.token');

        HouseholdInvitation::where('token_hash', hash('sha256', $secondToken))
            ->update(['expires_at' => now()->subMinute()]);

        Sanctum::actingAs($targetUser);
        $this->postJson('/api/v1/invitations/accept', ['token' => $secondToken])
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['token']);
    }

    public function test_non_owner_cannot_manage_invitations_and_reinvite_revokes_previous(): void
    {
        $owner = User::factory()->create();
        $member = User::factory()->create();
        $invitee = User::factory()->create(['email' => 'newbie@example.com']);

        $household = app(HouseholdService::class)->createHousehold($owner, 'River House');
        HouseholdMember::create([
            'household_id' => $household->id,
            'user_id' => $member->id,
            'role' => HouseholdRole::Member,
            'joined_at' => now(),
        ]);

        Sanctum::actingAs($member);
        $this->getJson("/api/v1/households/{$household->uuid}/invitations")->assertForbidden();
        $this->postJson("/api/v1/households/{$household->uuid}/invitations", [
            'email' => 'newbie@example.com',
        ])->assertForbidden();

        // Owner sends two invitations to the same email -> first is automatically revoked.
        Sanctum::actingAs($owner);
        $firstToken = (string) $this->postJson("/api/v1/households/{$household->uuid}/invitations", [
            'email' => 'newbie@example.com',
        ])->assertCreated()->json('data.token');

        $secondToken = (string) $this->postJson("/api/v1/households/{$household->uuid}/invitations", [
            'email' => 'newbie@example.com',
        ])->assertCreated()->json('data.token');

        // Pending list should show only the latest active invitation.
        $this->getJson("/api/v1/households/{$household->uuid}/invitations")
            ->assertOk()
            ->assertJsonCount(1, 'data');

        // Old token fails, new token succeeds.
        Sanctum::actingAs($invitee);
        $this->postJson('/api/v1/invitations/accept', ['token' => $firstToken])
            ->assertUnprocessable();
        $this->postJson('/api/v1/invitations/accept', ['token' => $secondToken])
            ->assertCreated();
    }
}

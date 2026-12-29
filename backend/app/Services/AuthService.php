<?php

namespace App\Services;

use App\Models\User;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\ValidationException;

class AuthService
{
    /**
     * @return array{user: User, token: string}
     */
    public function register(
        string $name,
        string $email,
        string $password,
        string $deviceName = 'mobile',
    ): array {
        $user = User::create([
            'name' => trim($name),
            'email' => mb_strtolower(trim($email)),
            'password' => $password,
        ]);

        $token = $user->createToken($deviceName)->plainTextToken;

        return [
            'user' => $user,
            'token' => $token,
        ];
    }

    /**
     * @return array{user: User, token: string}
     */
    public function login(
        string $email,
        string $password,
        string $deviceName = 'mobile',
    ): array {
        $normalizedEmail = mb_strtolower(trim($email));

        $user = User::where('email', $normalizedEmail)->first();

        if (! $user || ! Hash::check($password, $user->password)) {
            throw ValidationException::withMessages([
                'email' => ['The provided credentials are incorrect.'],
            ]);
        }

        $token = $user->createToken($deviceName)->plainTextToken;

        return [
            'user' => $user,
            'token' => $token,
        ];
    }

    public function logout(User $user): void
    {
        $user->currentAccessToken()->delete();
    }

    public function updateProfile(User $user, string $name, string $email): User
    {
        $user->forceFill([
            'name' => trim($name),
            'email' => mb_strtolower(trim($email)),
        ])->save();

        return $user->refresh();
    }

    public function updatePassword(
        User $user,
        string $currentPassword,
        string $newPassword,
    ): void {
        if (! Hash::check($currentPassword, $user->password)) {
            throw ValidationException::withMessages([
                'current_password' => ['The current password is incorrect.'],
            ]);
        }

        $user->forceFill([
            'password' => $newPassword,
        ])->save();

        $currentToken = $user->currentAccessToken();
        $currentTokenId = $currentToken->getKey();

        if ($currentTokenId !== null) {
            $user->tokens()->whereKeyNot($currentTokenId)->delete();
        }
    }
}

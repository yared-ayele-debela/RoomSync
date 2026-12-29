<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('settlements', function (Blueprint $table) {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('household_id')->constrained('households')->cascadeOnDelete();
            $table->foreignId('payer_user_id')->constrained('users')->restrictOnDelete();
            $table->foreignId('payee_user_id')->constrained('users')->restrictOnDelete();
            $table->foreignId('recorded_by_user_id')->constrained('users')->restrictOnDelete();
            $table->unsignedBigInteger('amount_cents');
            $table->char('currency_code', 3);
            $table->string('status', 20)->default('confirmed');
            $table->string('note', 255)->nullable();
            $table->timestamp('settled_at');
            $table->string('idempotency_key', 64)->nullable();
            $table->char('request_hash', 64)->nullable();
            $table->timestamps();
            $table->softDeletes();

            $table->unique(['household_id', 'idempotency_key']);
            $table->index(['household_id', 'settled_at']);
            $table->index(['household_id', 'payer_user_id']);
            $table->index(['household_id', 'payee_user_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('settlements');
    }
};

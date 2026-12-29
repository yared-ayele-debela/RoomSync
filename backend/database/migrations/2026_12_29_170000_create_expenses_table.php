<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('expenses', function (Blueprint $table) {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('household_id')->constrained('households')->cascadeOnDelete();
            $table->foreignId('paid_by_user_id')->constrained('users')->restrictOnDelete();
            $table->foreignId('created_by_user_id')->constrained('users')->restrictOnDelete();
            $table->string('title', 140);
            $table->text('description')->nullable();
            $table->string('category', 40)->nullable();
            $table->unsignedBigInteger('amount_cents');
            $table->char('currency_code', 3);
            $table->string('split_type', 20);
            $table->date('expense_date');
            $table->string('idempotency_key', 64)->nullable();
            $table->char('request_hash', 64)->nullable();
            $table->timestamps();
            $table->softDeletes();

            $table->unique(['household_id', 'idempotency_key']);
            $table->index(['household_id', 'expense_date']);
            $table->index(['household_id', 'paid_by_user_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('expenses');
    }
};

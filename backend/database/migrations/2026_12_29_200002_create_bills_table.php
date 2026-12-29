<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('bills', function (Blueprint $table) {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('household_id')->constrained('households')->cascadeOnDelete();
            $table->foreignId('created_by_user_id')->constrained('users')->restrictOnDelete();
            $table->foreignId('assigned_to_user_id')->nullable()->constrained('users')->nullOnDelete();
            $table->foreignId('paid_by_user_id')->nullable()->constrained('users')->nullOnDelete();
            $table->foreignId('parent_bill_id')->nullable()->constrained('bills')->nullOnDelete();
            $table->string('title', 140);
            $table->string('vendor', 100)->nullable();
            $table->text('notes')->nullable();
            $table->unsignedBigInteger('amount_cents');
            $table->char('currency_code', 3);
            $table->date('due_date');
            $table->string('status', 20)->default('pending');
            $table->string('recurrence_rule', 20)->default('none');
            $table->unsignedSmallInteger('recurrence_interval')->default(1);
            $table->unsignedTinyInteger('remind_days_before')->default(3);
            $table->timestamp('last_reminded_at')->nullable();
            $table->timestamp('paid_at')->nullable();
            $table->timestamps();
            $table->softDeletes();

            $table->index(['household_id', 'status', 'due_date']);
            $table->index(['status', 'due_date', 'last_reminded_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('bills');
    }
};

import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function response(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json",
    },
  });
}

function cleanError(error: unknown) {
  return error instanceof Error ? error.message : String(error);
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return response({ error: "Metode tidak diizinkan." }, 405);
  }

  try {
    const authorization = req.headers.get("Authorization");

    if (!authorization?.startsWith("Bearer ")) {
      return response({ error: "Silakan login terlebih dahulu." }, 401);
    }

    const token = authorization.slice(7).trim();

    if (!token) {
      return response({ error: "Sesi login tidak valid." }, 401);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const publishableKeysRaw = Deno.env.get("SUPABASE_PUBLISHABLE_KEYS");
    const secretKeysRaw = Deno.env.get("SUPABASE_SECRET_KEYS");

    if (!supabaseUrl || !publishableKeysRaw || !secretKeysRaw) {
      console.error("Konfigurasi environment belum lengkap.");
      return response({ error: "Konfigurasi server belum lengkap." }, 500);
    }

    const publishableKeys = JSON.parse(publishableKeysRaw);
    const secretKeys = JSON.parse(secretKeysRaw);
    const anonKey = publishableKeys.default;
    const serviceKey = secretKeys.default;

    if (!anonKey || !serviceKey) {
      return response({ error: "Konfigurasi kunci server tidak valid." }, 500);
    }

    const authClient = createClient(supabaseUrl, anonKey, {
      auth: { persistSession: false },
    });

    const { data: userData, error: authError } =
      await authClient.auth.getUser(token);

    if (authError || !userData.user) {
      return response({ error: "Sesi login tidak valid." }, 401);
    }

    const adminClient = createClient(supabaseUrl, serviceKey, {
      auth: { persistSession: false },
    });

    const actorId = userData.user.id;

    // Semua kewenangan diperiksa di server.
    const { data: adminProfile, error: profileError } = await adminClient
      .from("profiles")
      .select("role, is_active")
      .eq("id", actorId)
      .maybeSingle();

    if (
      profileError ||
      !adminProfile ||
      adminProfile.role !== "admin_utama" ||
      adminProfile.is_active !== true
    ) {
      console.error(
        "Pemeriksaan Admin Utama gagal:",
        profileError?.message ?? "Profil tidak memenuhi syarat.",
      );
      return response(
        { error: "Hanya Admin Utama aktif yang boleh mengelola akun." },
        403,
      );
    }

    const body = await req.json();

    if (!body || typeof body !== "object" || Array.isArray(body)) {
      return response({ error: "Format permintaan tidak valid." }, 400);
    }

    async function catatAudit(
      action: string,
      entityId: string,
      oldData: Record<string, unknown> | null,
      newData: Record<string, unknown> | null,
      details: string,
    ) {
      const { error } = await adminClient.from("audit_logs").insert({
        actor_id: actorId,
        action,
        entity_type: "profile",
        entity_id: entityId,
        old_data: oldData,
        new_data: newData,
        details,
      });

      if (error) {
        console.error("Pencatatan audit gagal:", error);
        throw new Error("Perubahan tidak dapat dicatat ke audit log.");
      }
    }

    // FITUR 1: DAFTAR AKUN
    if (body.action === "list") {
      const { data: accounts, error: listError } = await adminClient
        .from("profiles")
        .select("id, full_name, nta, role, is_active")
        .order("full_name", { ascending: true });

      if (listError) {
        console.error("Pengambilan daftar akun gagal:", listError);
        return response({ error: "Daftar akun gagal dimuat." }, 500);
      }

      const { data: deletedAccounts, error: deletedError } = await adminClient
        .from("account_deletions")
        .select("user_id");

      if (deletedError) {
        console.error("Pengambilan arsip akun gagal:", deletedError);
        return response({ error: "Daftar akun gagal dimuat." }, 500);
      }

      const deletedIds = new Set((deletedAccounts ?? []).map((item) => item.user_id));
      const visibleAccounts = (accounts ?? []).filter((account) => !deletedIds.has(account.id));

      return response({ success: true, accounts: visibleAccounts });
    }

    // FITUR 2: MEMBUAT AKUN
    // Kompatibel dengan formulir lama yang tidak mengirim action.
    if (!body.action || body.action === "create") {
      const fullName = String(body.full_name ?? "").trim();
      const nta = String(body.nta ?? "").trim();
      const password = String(body.password ?? "");
      const role = String(body.role ?? "admin");

      if (!fullName || !nta || !password) {
        return response({ error: "Semua data wajib diisi." }, 400);
      }
      if (fullName.length > 150) {
        return response({ error: "Nama terlalu panjang." }, 400);
      }
      if (!/^\d{2}\.\d{2}\.\d{2}\.\d{6}\.\d{4}$/.test(nta)) {
        return response({ error: "Format NTA tidak sesuai." }, 400);
      }
      if (password.length < 8 || password.length > 128) {
        return response(
          { error: "Kata sandi harus terdiri dari 8–128 karakter." },
          400,
        );
      }
      if (!["admin", "admin_utama"].includes(role)) {
        return response({ error: "Jenis akun tidak valid." }, 400);
      }

      const { data: existingProfile, error: duplicateError } =
        await adminClient
          .from("profiles")
          .select("id")
          .eq("nta", nta)
          .maybeSingle();

      if (duplicateError) {
        console.error("Pemeriksaan NTA gagal:", duplicateError);
        return response({ error: "Gagal memeriksa NTA." }, 500);
      }
      if (existingProfile) {
        return response({ error: "NTA sudah terdaftar." }, 409);
      }

      const internalEmail =
        `nta-${nta.replace(/\D/g, "")}@si-pram.example.com`;

      const { data: newUser, error: createError } =
        await adminClient.auth.admin.createUser({
          email: internalEmail,
          password,
          email_confirm: true,
        });

      if (createError || !newUser.user) {
        console.error("Pembuatan Auth gagal:", createError);
        return response(
          { error: "Gagal membuat akun. Periksa NTA dan coba kembali." },
          400,
        );
      }

      const newProfile = {
        id: newUser.user.id,
        full_name: fullName,
        nta,
        role,
        is_active: true,
      };

      const { error: insertError } = await adminClient
        .from("profiles")
        .insert(newProfile);

      if (insertError) {
        console.error("Penyimpanan profil gagal:", insertError);
        const { error: deleteError } =
          await adminClient.auth.admin.deleteUser(newUser.user.id);
        if (deleteError) {
          console.error("Pembersihan akun sementara gagal:", deleteError);
        }
        return response(
          { error: "Profil gagal dibuat. Periksa kembali sebelum mencoba lagi." },
          500,
        );
      }

      try {
        await catatAudit(
          "create_account",
          newUser.user.id,
          null,
          { full_name: fullName, nta, role, is_active: true },
          "Membuat akun baru.",
        );
      } catch (auditError) {
        // Batalkan pembuatan akun jika audit log gagal disimpan.
        await adminClient.from("profiles").delete().eq("id", newUser.user.id);
        await adminClient.auth.admin.deleteUser(newUser.user.id);
        console.error("Pembuatan akun dibatalkan:", cleanError(auditError));
        return response({ error: "Akun tidak dibuat karena audit log gagal." }, 500);
      }

      return response({
        success: true,
        message: "Akun berhasil dibuat.",
        nta,
        role,
      });
    }

        // FITUR 3: HAPUS AKUN DARI DAFTAR (ARSIP LUNAK)
    if (body.action === "delete") {
      const targetId = String(body.user_id ?? "").trim();

      if (!targetId) {
        return response({ error: "ID akun wajib diisi." }, 400);
      }

      if (targetId === actorId) {
        return response(
          { error: "Anda tidak dapat menghapus akun yang sedang digunakan." },
          403,
        );
      }

      const { data: target, error: targetError } = await adminClient
        .from("profiles")
        .select("id, full_name, nta, role, is_active")
        .eq("id", targetId)
        .maybeSingle();

      if (targetError) {
        console.error("Pemeriksaan akun yang akan dihapus gagal:", targetError);
        return response({ error: "Gagal memeriksa akun tujuan." }, 500);
      }
      if (!target) {
        return response({ error: "Akun tidak ditemukan." }, 404);
      }

      const { data: existingDeletion, error: deletionCheckError } = await adminClient
        .from("account_deletions")
        .select("user_id")
        .eq("user_id", targetId)
        .maybeSingle();

      if (deletionCheckError) {
        console.error("Pemeriksaan arsip akun gagal:", deletionCheckError);
        return response({ error: "Gagal memeriksa status akun." }, 500);
      }
      if (existingDeletion) {
        return response({ error: "Akun sudah dihapus dari daftar." }, 409);
      }

      if (target.role === "admin_utama" && target.is_active === true) {
        const { count, error: countError } = await adminClient
          .from("profiles")
          .select("id", { count: "exact", head: true })
          .eq("role", "admin_utama")
          .eq("is_active", true);

        if (countError) {
          console.error("Penghitungan Admin Utama gagal:", countError);
          return response({ error: "Gagal memeriksa jumlah Admin Utama aktif." }, 500);
        }
        if ((count ?? 0) <= 1) {
          return response(
            { error: "Tindakan ditolak. Sistem harus memiliki minimal satu Admin Utama aktif." },
            409,
          );
        }
      }

      const oldData = {
        full_name: target.full_name,
        nta: target.nta,
        role: target.role,
        is_active: target.is_active,
      };
      const deletedAt = new Date().toISOString();

      const { error: archiveError } = await adminClient
        .from("account_deletions")
        .insert({
          user_id: targetId,
          deleted_by: actorId,
          deleted_at: deletedAt,
          reason: "Dihapus oleh Admin Utama",
        });

      if (archiveError) {
        console.error("Pengarsipan akun gagal:", archiveError);
        return response({ error: "Akun gagal diarsipkan." }, 500);
      }

      const { data: updatedRows, error: updateError } = await adminClient
        .from("profiles")
        .update({ is_active: false })
        .eq("id", targetId)
        .select("id");

      if (updateError || !updatedRows || updatedRows.length !== 1) {
        await adminClient.from("account_deletions").delete().eq("user_id", targetId);
        console.error("Penonaktifan akun gagal:", updateError);
        return response({ error: "Akun gagal dinonaktifkan." }, 500);
      }

      try {
        await catatAudit(
          "delete_account",
          targetId,
          oldData,
          { ...oldData, is_active: false, deleted_at: deletedAt },
          "Menghapus akun dari daftar melalui arsip lunak.",
        );
      } catch (auditError) {
        const { error: rollbackError } = await adminClient
          .from("profiles")
          .update({ is_active: target.is_active })
          .eq("id", targetId);
        const { error: archiveRollbackError } = await adminClient
          .from("account_deletions")
          .delete()
          .eq("user_id", targetId);

        if (rollbackError || archiveRollbackError) {
          console.error("Pemulihan akun setelah audit gagal:", rollbackError, archiveRollbackError);
        }
        console.error("Penghapusan akun dibatalkan:", cleanError(auditError));
        return response({ error: "Penghapusan tidak dapat dicatat. Sistem telah mencoba membatalkannya." }, 500);
      }

      return response({
        success: true,
        message: "Akun berhasil dihapus dari daftar.",
        user_id: targetId,
      });
    }

    // FITUR 4: UBAH NAMA, PERAN, DAN STATUS AKUN
    if (body.action === "update") {
      const targetId = String(body.user_id ?? "").trim();

      if (!targetId) {
        return response({ error: "ID akun wajib diisi." }, 400);
      }

      // Pengelola tidak boleh mengubah peran/status/identitas akunnya sendiri.
      if (targetId === actorId) {
        return response(
          { error: "Anda tidak dapat mengubah akun sendiri melalui fitur ini." },
          403,
        );
      }

      const hasFullName = Object.prototype.hasOwnProperty.call(body, "full_name");
      const hasRole = Object.prototype.hasOwnProperty.call(body, "role");
      const hasActive = Object.prototype.hasOwnProperty.call(body, "is_active");

      if (!hasFullName && !hasRole && !hasActive) {
        return response({ error: "Tidak ada data yang perlu diubah." }, 400);
      }

      const { data: target, error: targetError } = await adminClient
        .from("profiles")
        .select("id, full_name, nta, role, is_active")
        .eq("id", targetId)
        .maybeSingle();

      if (targetError) {
        console.error("Pemeriksaan akun tujuan gagal:", targetError);
        return response({ error: "Gagal memeriksa akun tujuan." }, 500);
      }
      if (!target) {
        return response({ error: "Akun tidak ditemukan." }, 404);
      }

      const changes: Record<string, unknown> = {};

      if (hasFullName) {
        const fullName = String(body.full_name ?? "").trim();
        if (!fullName || fullName.length > 150) {
          return response(
            { error: "Nama wajib diisi dan maksimal 150 karakter." },
            400,
          );
        }
        changes.full_name = fullName;
      }

      if (hasRole) {
        const role = String(body.role);
        if (!["admin", "admin_utama"].includes(role)) {
          return response({ error: "Jenis akun tidak valid." }, 400);
        }
        changes.role = role;
      }

      if (hasActive) {
        if (typeof body.is_active !== "boolean") {
          return response({ error: "Status akun harus berupa true atau false." }, 400);
        }
        changes.is_active = body.is_active;
      }

      const nextRole = String(changes.role ?? target.role);
      const nextActive = Boolean(changes.is_active ?? target.is_active);

      // Jangan sampai sistem kehilangan seluruh Admin Utama aktif.
      const removingActiveSuperAdmin =
        target.role === "admin_utama" &&
        target.is_active === true &&
        (nextRole !== "admin_utama" || nextActive !== true);

      if (removingActiveSuperAdmin) {
        const { count, error: countError } = await adminClient
          .from("profiles")
          .select("id", { count: "exact", head: true })
          .eq("role", "admin_utama")
          .eq("is_active", true);

        if (countError) {
          console.error("Penghitungan Admin Utama gagal:", countError);
          return response(
            { error: "Gagal memeriksa jumlah Admin Utama aktif." },
            500,
          );
        }

        if ((count ?? 0) <= 1) {
          return response(
            {
              error:
                "Tindakan ditolak. Sistem harus memiliki minimal satu Admin Utama aktif.",
            },
            409,
          );
        }
      }

      const oldData = {
        full_name: target.full_name,
        role: target.role,
        is_active: target.is_active,
      };

      const { data: updatedRows, error: updateError } = await adminClient
        .from("profiles")
        .update(changes)
        .eq("id", targetId)
        .select("id, full_name, nta, role, is_active");

      if (updateError || !updatedRows || updatedRows.length !== 1) {
        console.error("Perubahan akun gagal:", updateError);
        return response({ error: "Perubahan akun gagal disimpan." }, 500);
      }

      const updated = updatedRows[0];
      const newData = {
        full_name: updated.full_name,
        role: updated.role,
        is_active: updated.is_active,
      };

      try {
        await catatAudit(
          "update_account",
          targetId,
          oldData,
          newData,
          "Memperbarui data akun.",
        );
      } catch (auditError) {
        // Upaya mengembalikan profil jika audit gagal.
        const { error: rollbackError } = await adminClient
          .from("profiles")
          .update(oldData)
          .eq("id", targetId);

        if (rollbackError) {
          console.error("Pemulihan profil setelah audit gagal:", rollbackError);
        }
        console.error("Perubahan akun dibatalkan:", cleanError(auditError));
        return response(
          { error: "Perubahan tidak dapat dicatat. Sistem telah mencoba membatalkannya." },
          500,
        );
      }

      return response({
        success: true,
        message: "Data akun berhasil diperbarui.",
        account: updated,
      });
    }

    return response({ error: "Aksi tidak dikenali." }, 400);
  } catch (error) {
    console.error("manage-users error:", error);
    return response({ error: "Terjadi kesalahan pada server." }, 500);
  }
});

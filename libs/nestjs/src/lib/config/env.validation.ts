import { z } from "zod";

const envSchema = z.object({
    PORT: z.coerce.number().int().positive().default(3000),
    MONGO_URL: z.string().min(1),
    REDIS_URL: z.string().min(1),
    KAFKA_BROKERS: z.string().min(1),
});

export type Env = z.infer<typeof envSchema>;

export function validateEnv(config: Record<string, unknown>): Env {
    const parsed = envSchema.safeParse(config);
    if (!parsed.success) {
        throw new Error(
            `Invalid environment configuration:\n${parsed.error.issues
                .map((issue) => `  ${issue.path.join(".")}: ${issue.message}`)
                .join("\n")}`,
        );
    }
    return parsed.data;
}